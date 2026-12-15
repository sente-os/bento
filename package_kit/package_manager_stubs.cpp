// Installing and uninstalling through Package Kit's BPackageManager, as
// pkgman does: the solver picks what else must change, packages are fetched
// and checked, and package_daemon activates them in one transaction.
//
// A change is long, so it runs on a thread of its own and OCaml never runs
// there. It reports as the GUI's windows do: it queues what happened and
// writes a byte to a pipe whose read end OCaml waits on with Eio.
//
// BPackageManager is a private header.

#include <package/manager/Exceptions.h>
#include <package/manager/PackageManager.h>
#include <package/solver/SolverPackage.h>
#include <package/solver/SolverProblem.h>

#include <Job.h>
#include <OS.h>

#include <fcntl.h>
#include <string.h>
#include <unistd.h>

#include <deque>
#include <map>
#include <mutex>
#include <new>
#include <string>
#include <vector>

extern "C" {
#include <caml/alloc.h>
#include <caml/fail.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>
#include <caml/threads.h>
}

using namespace BPackageKit;
using namespace BPackageKit::BManager::BPrivate;

namespace {

// Package_kit's raw event: its constructors with arguments in order, then
// its constant ones.
enum Kind { kPlanned, kDownloading, kFinished, kApplying, kDeclined };

struct Event {
  Kind kind;
  std::vector<std::string> install, uninstall;  // kPlanned
  std::string package;                          // kDownloading
  float fraction;                               // kDownloading
  bool failed;                                  // kFinished
  std::string message;                          // kFinished, when failed
};

struct Job {
  int fd;
  int kind;  // 0 install, 1 uninstall, 2 update
  std::vector<std::string> names;
  std::vector<std::string> files;  // more packages the solver may pick
  thread_id thread;
  // The plan waits for OCaml's answer, given once.
  sem_id decided;
  bool proceed = false;
  std::mutex lock;
  std::deque<Event> events;

  void Push(Event event) {
    {
      std::lock_guard<std::mutex> guard(lock);
      events.push_back(std::move(event));
    }
    // The write end is non-blocking: a full pipe already wakes OCaml.
    char byte = 0;
    if (write(fd, &byte, 1) < 0) {
    }
  }
};

// Touched by the OCaml thread alone.
std::map<int, Job*> jobs;
int next_job = 0;

std::vector<std::string> names_of(const BObjectList<BSolverPackage>& packages) {
  std::vector<std::string> names;
  for (int32 i = 0; i < packages.CountItems(); i++)
    names.push_back(packages.ItemAt(i)->Name().String());
  return names;
}

class Manager : public BPackageManager, public BPackageManager::UserInteractionHandler {
 public:
  explicit Manager(Job* job)
      : BPackageManager(B_PACKAGE_INSTALLATION_LOCATION_SYSTEM, &interface_, this),
        job_(job) {}

  // There is no one to ask which way out of a conflict: what the solver
  // found is the error.
  void HandleProblems() override {
    BString problems;
    for (int32 i = 0; i < fSolver->CountProblems(); i++) {
      if (i > 0) problems << "; ";
      problems << fSolver->ProblemAt(i)->ToString();
    }
    throw BFatalErrorException("%s", problems.String());
  }

  // What the change takes along is OCaml's to accept: the thread waits for
  // its answer.
  void ConfirmChanges(bool) override {
    Event event{kPlanned, {}, {}, {}, 0, false, {}};
    for (int32 i = 0; i < fInstalledRepositories.CountItems(); i++) {
      InstalledRepository* repository = fInstalledRepositories.ItemAt(i);
      for (auto& name : names_of(repository->PackagesToActivate())) event.install.push_back(name);
      for (auto& name : names_of(repository->PackagesToDeactivate()))
        event.uninstall.push_back(name);
    }
    job_->Push(std::move(event));
    while (acquire_sem(job_->decided) == B_INTERRUPTED) {
    }
    if (!job_->proceed) throw BAbortedByUserException();
  }

  // The newest of a package is what Bento shows, whichever repository has it,
  // and so what the solver is to take: it would go by their priorities first.
  void TakeTheNewest(bool refresh) {
    Init(B_ADD_INSTALLED_REPOSITORIES | B_ADD_REMOTE_REPOSITORIES |
         (refresh ? B_REFRESH_REPOSITORIES : 0));
    for (int32 i = 0; i < fOtherRepositories.CountItems(); i++)
      fOtherRepositories.ItemAt(i)->SetPriority(kPriority);
    fLocalRepository->SetPriority(kPriority);
  }

  // The solver takes these as it takes what a repository offers.
  void Offer(const std::vector<std::string>& files) {
    // One that cannot be read is only not offered.
    for (auto& file : files) {
      BPackageInfo info;
      if (info.ReadFromPackageFile(file.c_str()) == B_OK && info.InitCheck() == B_OK)
        fLocalRepository->AddLocalPackage(file.c_str());
    }
  }

  void Warn(status_t, const char*, ...) override {}

  void ProgressPackageDownloadStarted(const char* package) override {
    last_ = -1;
    Downloading(package, 0);
  }

  void ProgressPackageDownloadActive(const char* package, float fraction, off_t,
                                     off_t) override {
    Downloading(package, fraction);
  }

  void ProgressPackageDownloadComplete(const char* package) override { Downloading(package, 1); }

  void ProgressStartApplyingChanges(InstalledRepository&) override {
    job_->Push({kApplying, {}, {}, {}, 0, false, {}});
  }

  // What a failed fetch said, for the message if the change fails with it.
  void JobFailed(BSupportKit::BJob* job) override { failed_job_ = job->ErrorString().String(); }

  const std::string& FailedJob() const { return failed_job_; }

 private:
  static const int32 kPriority = 1;

  // A percent at a time: more would only wake OCaml for nothing.
  void Downloading(const char* package, float fraction) {
    int percent = static_cast<int>(fraction * 100);
    if (percent == last_) return;
    last_ = percent;
    job_->Push({kDownloading, {}, {}, package, fraction, false, {}});
  }

  ClientInstallationInterface interface_;
  Job* job_;
  int last_ = -1;
  std::string failed_job_;
};

int32 run(void* data) {
  Job* job = static_cast<Job*>(data);
  std::vector<const char*> names;
  for (auto& name : job->names) names.push_back(name.c_str());
  Event finished{kFinished, {}, {}, {}, 0, false, {}};
  std::string failed_job;
  try {
    Manager manager(job);
    try {
      if (job->kind != 1) manager.TakeTheNewest(job->kind == 2 || !job->files.empty());
      manager.Offer(job->files);
      if (job->kind == 0)
        manager.Install(names.data(), names.size());
      else if (job->kind == 1)
        manager.Uninstall(names.data(), names.size());
      else
        manager.Update(names.data(), names.size());
    } catch (...) {
      failed_job = manager.FailedJob();
      throw;
    }
  } catch (BNothingToDoException&) {
    // Already as asked: done.
  } catch (BAbortedByUserException&) {
    finished.kind = kDeclined;
  } catch (BFatalErrorException& e) {
    finished.failed = true;
    finished.message = e.Message().String();
    if (e.Error() != B_OK) finished.message += std::string(": ") + strerror(e.Error());
    if (!e.Details().IsEmpty()) finished.message += std::string(" (") + e.Details().String() + ")";
    if (!failed_job.empty()) finished.message += std::string(" (") + failed_job + ")";
  } catch (BException& e) {
    finished.failed = true;
    finished.message = e.Message().String();
  } catch (std::bad_alloc&) {
    finished.failed = true;
    finished.message = "out of memory";
  }
  job->Push(std::move(finished));
  return 0;
}

// Into OCaml. Every field's value is made before the block that holds it:
// an allocation may move a block.

value cons(value head, value tail) {
  CAMLparam2(head, tail);
  CAMLlocal1(cell);
  cell = caml_alloc_small(2, 0);
  Field(cell, 0) = head;
  Field(cell, 1) = tail;
  CAMLreturn(cell);
}

value string_list(const std::vector<std::string>& strings) {
  CAMLparam0();
  CAMLlocal2(list, s);
  list = Val_emptylist;
  for (auto it = strings.rbegin(); it != strings.rend(); ++it) {
    s = caml_copy_string(it->c_str());
    list = cons(s, list);
  }
  CAMLreturn(list);
}

value event_value(const Event& e) {
  CAMLparam0();
  CAMLlocal3(a, b, event);
  switch (e.kind) {
    case kPlanned:
      a = string_list(e.install);
      b = string_list(e.uninstall);
      event = caml_alloc_small(2, kPlanned);
      Field(event, 0) = a;
      Field(event, 1) = b;
      break;
    case kDownloading:
      a = caml_copy_string(e.package.c_str());
      b = caml_copy_double(e.fraction);
      event = caml_alloc_small(2, kDownloading);
      Field(event, 0) = a;
      Field(event, 1) = b;
      break;
    case kFinished:
      // string option: None, or Some message.
      b = Val_none;
      if (e.failed) {
        a = caml_copy_string(e.message.c_str());
        b = caml_alloc_small(1, 0);
        Field(b, 0) = a;
      }
      event = caml_alloc_small(1, kFinished);
      Field(event, 0) = b;
      break;
    case kApplying:
      event = Val_int(0);
      break;
    case kDeclined:
      event = Val_int(1);
      break;
  }
  CAMLreturn(event);
}

Job* job_of(value id) {
  auto found = jobs.find(Int_val(id));
  if (found == jobs.end()) caml_invalid_argument("Package_kit: no such change");
  return found->second;
}

}  // namespace

extern "C" {

value package_kit_change_start(value fd, value kind, value names, value files) {
  CAMLparam4(fd, kind, names, files);
  Job* job = new Job();
  job->fd = Int_val(fd);
  fcntl(job->fd, F_SETFL, fcntl(job->fd, F_GETFL) | O_NONBLOCK);
  job->kind = Int_val(kind);
  job->decided = create_sem(0, "package change decided");
  for (value l = names; l != Val_emptylist; l = Field(l, 1))
    job->names.push_back(String_val(Field(l, 0)));
  for (value l = files; l != Val_emptylist; l = Field(l, 1))
    job->files.push_back(String_val(Field(l, 0)));
  job->thread = spawn_thread(run, "package change", B_NORMAL_PRIORITY, job);
  if (job->thread < 0) {
    delete_sem(job->decided);
    delete job;
    caml_failwith("Package_kit: no thread for the change");
  }
  int id = next_job++;
  jobs[id] = job;
  resume_thread(job->thread);
  CAMLreturn(Val_int(id));
}

// The queued events, oldest first.
value package_kit_change_poll(value id) {
  CAMLparam1(id);
  CAMLlocal2(list, event);
  Job* job = job_of(id);
  std::deque<Event> taken;
  {
    std::lock_guard<std::mutex> guard(job->lock);
    taken.swap(job->events);
  }
  list = Val_emptylist;
  for (auto e = taken.rbegin(); e != taken.rend(); ++e) {
    event = event_value(*e);
    list = cons(event, list);
  }
  CAMLreturn(list);
}

// OCaml's answer to the plan.
value package_kit_change_decide(value id, value proceed) {
  CAMLparam2(id, proceed);
  Job* job = job_of(id);
  job->proceed = Bool_val(proceed);
  release_sem(job->decided);
  CAMLreturn(Val_unit);
}

// Waits for the change's thread, which has finished or is about to: one
// still waiting for an answer, because its fiber was cancelled, is declined.
// Deleting the semaphore wakes it if no answer came.
value package_kit_change_finish(value id) {
  CAMLparam1(id);
  Job* job = job_of(id);
  jobs.erase(Int_val(id));
  delete_sem(job->decided);
  status_t exit_value;
  caml_release_runtime_system();
  wait_for_thread(job->thread, &exit_value);
  caml_acquire_runtime_system();
  delete job;
  CAMLreturn(Val_unit);
}

}  // extern "C"
