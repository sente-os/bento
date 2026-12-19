// The engine (engine/README.md) for OCaml. Its work is long, so each call
// runs on a system thread with the runtime let go: what it needs is copied
// in first, and what it found is made into OCaml values at the end.
//
// air/OS alone has airos_boot_control.h, and no macro tells it from Haiku.
// Where it is not, this is the stubs any other system has.

#if __has_include(<airos_boot_control.h>)

#include <Application.h>
#include <Notification.h>
#include <Roster.h>
#include <RosterPrivate.h>

#include <airos_boot_control.h>

#include <filesystem>
#include <mutex>
#include <string>
#include <system_error>
#include <vector>

#include <dirent.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>

#include "Constants.h"
#include "Feed.h"
#include "Release.h"
#include "Settings.h"
#include "SystemState.h"
#include "Updater.h"

extern "C" {
#include <caml/alloc.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>
#include <caml/threads.h>
}

namespace {

// What the work under way says of itself, which OCaml reads as it goes, and
// how to stop it.
std::mutex shared;
// Held apart from [shared]: a transfer told to stop may report as it does.
std::mutex working_lock;
Updater* working = nullptr;
std::string status;
float fraction = -1;
// Whether the work may still be stopped: what has begun to install ends.
bool stoppable = false;

class Listener : public UpdaterListener {
 public:
  void UpdaterStatus(const char* text) override {
    std::lock_guard<std::mutex> guard(shared);
    status = text;
    fraction = -1;
  }
  void UpdaterProgress(float value) override {
    std::lock_guard<std::mutex> guard(shared);
    fraction = value;
  }
};

// An updater that cancel reaches while it lives.
struct Work {
  Listener listener;
  Updater updater{&listener};
  Work() {
    std::lock_guard<std::mutex> stop(working_lock);
    std::lock_guard<std::mutex> guard(shared);
    working = &updater;
    status.clear();
    fraction = -1;
    stoppable = true;
  }
  // From here on a cancel is too late: whether none came before.
  bool Begin() {
    std::lock_guard<std::mutex> stop(working_lock);
    std::lock_guard<std::mutex> guard(shared);
    stoppable = false;
    return !updater.IsCancelled();
  }
  ~Work() {
    std::lock_guard<std::mutex> stop(working_lock);
    working = nullptr;
  }
};

std::string reason(status_t error, const BString& said) {
  if (error == B_OK) return "";
  return said.IsEmpty() ? strerror(error) : said.String();
}

// raw.ml's outcome: Done, Cancelled or Failed of a reason.
value outcome_of(status_t error, const BString& said, bool cancelled) {
  CAMLparam0();
  CAMLlocal2(r, text);
  if (error == B_OK) CAMLreturn(Val_int(0));
  if (cancelled) CAMLreturn(Val_int(1));
  text = caml_copy_string(reason(error, said).c_str());
  r = caml_alloc_small(1, 0);
  Field(r, 0) = text;
  CAMLreturn(r);
}

// What the feed says a release changed, app by app, then the system.
BString notes_of(const BMessage& changes, const char* title) {
  BString text;
  BMessage apps;
  if (json::Object(changes, "apps", apps)) {
    BMessage app;
    for (int32 i = 0; json::At(apps, i, app); i++) {
      BMessage commits;
      if (!json::Object(app, "commits", commits) || json::Count(commits) == 0) continue;
      text << "\n" << json::String(app, "name") << ":\n";
      BMessage commit;
      for (int32 j = 0; json::At(commits, j, commit); j++)
        text << "• " << json::String(commit, "subject") << "\n";
    }
  }
  BMessage haiku;
  if (json::Object(changes, "haiku", haiku) && json::Count(haiku) > 0) {
        if (!text.IsEmpty()) text << "\n";
    BMessage commit;
    for (int32 i = 0; json::At(haiku, i, commit); i++)
      text << "• " << json::String(commit, "subject") << "\n";
    int32 more = (int32)json::Number(changes, "haiku_more", 0);
    if (more > 0) text << "… and " << more << " more\n";
  }
  if (!text.IsEmpty()) text.Prepend(BString(title) << "\n");
  return text;
}

// What the installed release changed since the version used before it, when
// that is an older one; a version is the time it was made, so they sort.
BString installed_notes(const Feed& feed, const char* id, const BString& before) {
  BString notes;
  const FeedBuild* installed = feed.FindBuild(id);
  if (installed == nullptr) return notes;
  for (int32 i = 0; const FeedBuild* build = feed.BuildAt(i); i++) {
    if (build->version > installed->version) continue;
    bool since = !before.IsEmpty() && build->version > before;
    if (build->id != id && !since) break;
    BString some = notes_of(build->changes, Release::TitleForVersion(build->version));
    if (some.IsEmpty()) continue;
    if (!notes.IsEmpty()) notes << "\n";
    notes << some;
  }
  return notes;
}

struct Row {
  BString name, from, to, size;
};

// A row a package a plan changes: one it adds has no "from", one it takes
// away no "to".
std::vector<Row> rows_of(const UpdatePlan& plan) {
  std::vector<Row> rows;
  BStringList removed(plan.deactivate);
  for (int32 i = 0; const PlannedPackage* package = plan.activate.ItemAt(i); i++) {
    Row row{Updater::PackageNameOf(package->file), "", Updater::VersionOf(package->file),
            package->download ? Updater::FormatSize(package->size) : BString()};
    for (int32 j = 0; j < removed.CountStrings(); j++) {
      if (Updater::PackageNameOf(removed.StringAt(j)) == row.name) {
        row.from = Updater::VersionOf(removed.StringAt(j));
        removed.Remove(j);
        break;
      }
    }
    rows.push_back(row);
  }
  for (int32 i = 0; i < removed.CountStrings(); i++)
    rows.push_back(
        {Updater::PackageNameOf(removed.StringAt(i)), Updater::VersionOf(removed.StringAt(i)), "", ""});
  return rows;
}

// Whether a download was stopped before its end.
bool downloads_begun() {
  DIR* dir = opendir(kDownloadsDirectory);
  if (dir == nullptr) return false;
  bool begun = false;
  while (dirent* entry = readdir(dir))
    if (BString(entry->d_name).FindFirst(".hpkg") >= 0) begun = true;
  closedir(dir);
  return begun;
}

void notify(const char* title, const char* text) {
  // Not Bento's own signature: it launches once, and may be running.
  if (be_app == nullptr) new BApplication("application/x-vnd.sente-bento-check");
  BNotification notification(B_INFORMATION_NOTIFICATION);
  notification.SetGroup("Bento");
  notification.SetTitle(title);
  notification.SetContent(text);
  notification.SetOnClickApp("application/x-vnd.sente-bento");
  notification.Send(10 * 1000000);
}

}  // namespace

extern "C" {

value system_update_on_airos(value unit) { return Val_true; }


value system_update_cancel(value unit) {
  std::lock_guard<std::mutex> stop(working_lock);
  if (working != nullptr && stoppable) working->Cancel();
  return Val_unit;
}

value system_update_progress(value unit) {
  CAMLparam1(unit);
  CAMLlocal3(r, text, part);
  std::string said;
  float done;
  bool stops;
  {
    std::lock_guard<std::mutex> guard(shared);
    said = status;
    done = fraction;
    stops = stoppable;
  }
  text = caml_copy_string(said.c_str());
  part = caml_copy_double(done);
  r = caml_alloc_small(3, 0);
  Field(r, 0) = text;
  Field(r, 1) = part;
  Field(r, 2) = Val_bool(stops);
  CAMLreturn(r);
}

// Raw.system option: none where no air/OS release is installed.
value system_update_read(value unit) {
  CAMLparam1(unit);
  CAMLlocal5(r, system, list, cell, item);
  CAMLlocal1(text);
  caml_release_runtime_system();
  Updater updater;
  Release installed;
  SystemState state;
  bool known = updater.LoadInstalledRelease(installed) == B_OK && state.Load() == B_OK;
  LastBoot last = SystemState::ReadLastBoot();
  TrialInfo trial;
  SystemState::ReadTrial(trial);
  bool paused = downloads_begun();
  std::vector<bool> failed;
  for (int32 i = 0; i < state.CountVersions(); i++)
    failed.push_back(SystemState::IsFailedRelease(state.VersionAt(i)->releaseVersion));
  caml_acquire_runtime_system();
  if (!known) CAMLreturn(Val_none);

  list = Val_emptylist;
  for (int32 i = state.CountVersions() - 1; i >= 0; i--) {
    const InstalledVersion* version = state.VersionAt(i);
    item = caml_alloc(9, 0);
    const BString& release =
        version->releaseVersion.IsEmpty() ? version->systemPackage : version->releaseVersion;
    const BString texts[] = {version->state, version->Title(), version->Revision(),
                             version->latest ? BString() : version->StateTitle(), release};
    for (int j = 0; j < 5; j++) {
      text = caml_copy_string(texts[j].String());
      Store_field(item, j, text);
    }
    Store_field(item, 5, Val_bool(version->latest));
    Store_field(item, 6, Val_bool(version->running));
    Store_field(item, 7, Val_bool(version->bootable));
    Store_field(item, 8, Val_bool(failed[i]));
    cell = caml_alloc_small(2, 0);
    Field(cell, 0) = item;
    Field(cell, 1) = list;
    list = cell;
  }
  system = caml_alloc(8, 0);
  text = caml_copy_string(installed.Title().String());
  Store_field(system, 0, text);
  text = caml_copy_string(installed.ShortRevision().String());
  Store_field(system, 1, text);
  Store_field(system, 2, list);
  Store_field(system, 3, Val_bool(state.RunningLatest()));
  Store_field(system, 4, Val_bool(state.RestartPending()));
  text = caml_copy_string(last.mode.String());
  Store_field(system, 5, text);
  Store_field(system, 6, Val_bool(trial.exists));
  Store_field(system, 7, Val_bool(paused));
  r = caml_alloc_small(1, 0);
  Field(r, 0) = system;
  CAMLreturn(r);
}

// Raw.found: Newest of notes, Newer of a release, or Unknown of why.
value system_update_check(value unit) {
  CAMLparam1(unit);
  CAMLlocal5(r, release, list, cell, item);
  CAMLlocal1(text);
  caml_release_runtime_system();
  BString error, notes;
  status_t result;
  std::vector<Row> rows;
  UpdatePlan plan;
  Release newest;
  BString revision;
  bool newer = false;
  {
    Work work;
    Feed feed;
    result = work.updater.Check(feed, error);
    const FeedBuild* latest = result == B_OK ? feed.Latest() : nullptr;
    newer = latest != nullptr && work.updater.IsNewer(*latest);
    if (newer) {
      for (int32 i = 0; const FeedBuild* build = feed.BuildAt(i); i++) {
        if (!work.updater.IsNewer(*build)) break;
        BString some = notes_of(build->changes, Release::TitleForVersion(build->version));
        if (!some.IsEmpty()) {
          if (!notes.IsEmpty()) notes << "\n";
          notes << some;
        }
      }
      SystemState state;
      result = work.updater.FetchRelease(*latest, newest, error);
      if (result == B_OK) result = state.Load();
      if (result == B_OK)
        result = work.updater.PlanUpdate(newest, state, plan, error, &feed);
      if (result == B_OK) rows = rows_of(plan);
    } else if (result == B_OK) {
      Release installed;
      SystemState state;
      if (work.updater.LoadInstalledRelease(installed) == B_OK && state.Load() == B_OK) {
        BString before;
        for (int32 i = 0; i < state.CountVersions() && before.IsEmpty(); i++)
          if (state.VersionAt(i)->releaseVersion != state.VersionAt(0)->releaseVersion)
            before = state.VersionAt(i)->releaseVersion;
        notes = installed_notes(feed, installed.Id(), before);
      }
    }
  }
  std::string why = reason(result, error);
  caml_acquire_runtime_system();

  if (result != B_OK) {
    text = caml_copy_string(why.c_str());
    r = caml_alloc_small(1, 2);
    Field(r, 0) = text;
    CAMLreturn(r);
  }
  if (!newer) {
    text = caml_copy_string(notes.String());
    r = caml_alloc_small(1, 0);
    Field(r, 0) = text;
    CAMLreturn(r);
  }
  list = Val_emptylist;
  for (size_t i = rows.size(); i-- > 0;) {
    item = caml_alloc(4, 0);
    text = caml_copy_string(rows[i].name.String());
    Store_field(item, 0, text);
    text = caml_copy_string(rows[i].from.String());
    Store_field(item, 1, text);
    text = caml_copy_string(rows[i].to.String());
    Store_field(item, 2, text);
    text = caml_copy_string(rows[i].size.String());
    Store_field(item, 3, text);
    cell = caml_alloc_small(2, 0);
    Field(cell, 0) = item;
    Field(cell, 1) = list;
    list = cell;
  }
  release = caml_alloc(6, 0);
  const BString texts[] = {newest.Id(), newest.Title(), newest.ShortRevision(),
                           Updater::FormatSize(plan.downloadBytes), notes};
  for (int j = 0; j < 5; j++) {
    text = caml_copy_string(texts[j].String());
    Store_field(release, j, text);
  }
  Store_field(release, 5, list);
  r = caml_alloc_small(1, 1);
  Field(r, 0) = release;
  CAMLreturn(r);
}

value system_update_install(value id_value) {
  CAMLparam1(id_value);
  std::string id = String_val(id_value);
  caml_release_runtime_system();
  BString error;
  status_t result;
  bool cancelled;
  {
    Work work;
    Feed feed;
    Release release;
    SystemState state;
    UpdatePlan plan;
    result = work.updater.Check(feed, error);
    const FeedBuild* build = result == B_OK ? feed.FindBuild(id.c_str()) : nullptr;
    if (result == B_OK && build == nullptr) {
      error = "air/OS no longer offers that version: look for updates again.";
      result = B_ENTRY_NOT_FOUND;
    }
    if (result == B_OK) result = work.updater.FetchRelease(*build, release, error);
    if (result == B_OK) result = state.Load();
    if (result == B_OK) result = work.updater.CheckPreconditions(state, error);
    if (result == B_OK)
      result = work.updater.PlanUpdate(release, state, plan, error, &feed);
    if (result == B_OK) result = work.updater.Download(plan, error);
    if (result == B_OK && !work.Begin()) result = B_CANCELED;
    if (result == B_OK) result = work.updater.Apply(plan, error);
    cancelled = work.updater.IsCancelled();
  }
  caml_acquire_runtime_system();
  CAMLreturn(outcome_of(result, error, cancelled));
}

value system_update_go_back(value state_value) {
  CAMLparam1(state_value);
  std::string name = String_val(state_value);
  caml_release_runtime_system();
  BString error;
  status_t result;
  {
    Work work;
    SystemState state;
    UpdatePlan plan;
    result = state.Load();
    const InstalledVersion* version =
        result == B_OK ? state.FindState(name.c_str()) : nullptr;
    if (result == B_OK && version == nullptr) {
      error = "That version is no longer installed.";
      result = B_ENTRY_NOT_FOUND;
    }
    if (result == B_OK) result = work.updater.CheckPreconditions(state, error);
    if (result == B_OK) result = work.updater.PlanGoBack(*version, state, plan, error);
    if (result == B_OK) result = work.updater.Apply(plan, error);
  }
  caml_acquire_runtime_system();
  CAMLreturn(outcome_of(result, error, false));
}

// The update that did not start, tried once more.
value system_update_retry(value unit) {
  CAMLparam1(unit);
  caml_release_runtime_system();
  BString error, report;
  TrialInfo trial;
  status_t result = SystemState::ReadTrial(trial);
  if (result != B_OK) error = "There is no update to try again.";
  if (result == B_OK) result = SystemState::ResetTrialAttempts();
  if (result == B_OK) {
    Updater::Log("asked to try %s again", trial.release.String());
    Updater updater;
    result = updater.SyncBootFiles(report);
  }
  caml_acquire_runtime_system();
  CAMLreturn(outcome_of(result, error, false));
}

// The version that runs made the current one again.
value system_update_keep(value unit) {
  CAMLparam1(unit);
  caml_release_runtime_system();
  BString error;
  status_t result;
  {
    Work work;
    result = work.updater.RemoveFailedUpdate(error);
  }
  caml_acquire_runtime_system();
  CAMLreturn(outcome_of(result, error, false));
}

// What a stopped update had downloaded, deleted.
value system_update_discard(value unit) {
  CAMLparam1(unit);
  caml_release_runtime_system();
  BString error;
  status_t result = B_OK;
  {
    std::lock_guard<std::mutex> stop(working_lock);
    if (working != nullptr) {
      result = B_BUSY;
      error = "An update is being installed.";
    } else {
      std::error_code failed;
      std::filesystem::remove_all(kDownloadsDirectory, failed);
      if (failed) {
        result = B_ERROR;
        error.SetToFormat("cannot delete %s: %s", kDownloadsDirectory, failed.message().c_str());
      }
    }
  }
  caml_acquire_runtime_system();
  CAMLreturn(outcome_of(result, error, false));
}

value system_update_restart(value unit) {
  CAMLparam1(unit);
  caml_release_runtime_system();
  // Each application is asked to quit, and may ask to save its work.
  status_t result = BRoster::Private().ShutDown(true, false, false);
  caml_acquire_runtime_system();
  CAMLreturn(outcome_of(result, "", false));
}

value system_update_settings(value unit) {
  CAMLparam1(unit);
  CAMLlocal1(r);
  Settings settings;
  settings.Load();
  r = caml_alloc_small(2, 0);
  Field(r, 0) = Val_bool(settings.checkAutomatically);
  Field(r, 1) = Val_long(settings.versionsToKeep);
  CAMLreturn(r);
}

value system_update_set_settings(value daily, value keep) {
  CAMLparam2(daily, keep);
  Settings settings;
  settings.Load();
  settings.checkAutomatically = Bool_val(daily);
  settings.versionsToKeep = Long_val(keep);
  status_t result = settings.Save();
  CAMLreturn(outcome_of(result, "", false));
}

// After each start, as System Updater's --boot-check: a new version that
// reached the desktop is kept, and one that did not is told of.
value system_update_boot_check(value unit) {
  CAMLparam1(unit);
  caml_release_runtime_system();
  BString report;
  Updater updater;
  status_t result = updater.BootCheck(report, true);
  LastBoot last = SystemState::ReadLastBoot();
  if (last.mode == AIROS_BOOT_MODE_FALLBACK)
    notify("The air/OS update did not start",
           "air/OS started the version before it. Open Bento to try the update again or to "
           "remove it.");
  else if (last.mode == AIROS_BOOT_MODE_RECOVERY)
    notify("air/OS recovered from an update",
           "An update was cut short, so air/OS started the version before it. Open Bento to "
           "try again.");
  else if (last.mode == AIROS_BOOT_MODE_NEXT && !last.state.IsEmpty())
    notify("An older air/OS version runs",
           "This start runs an older version, as you asked. The next start is the current "
           "version again.");
  caml_acquire_runtime_system();
  CAMLreturn(outcome_of(result, report, false));
}

// The look for a new release once a day, as a network comes up.
value system_update_daily_check(value unit) {
  CAMLparam1(unit);
  caml_release_runtime_system();
  BString error;
  status_t result = B_OK;
  Settings settings;
  settings.Load();
  struct stat st;
  time_t now = time(nullptr);
  struct tm then, today;
  bool due = stat(kCheckFile, &st) != 0 || st.st_mtime > now ||
             (localtime_r(&st.st_mtime, &then), localtime_r(&now, &today),
              then.tm_year != today.tm_year || then.tm_yday != today.tm_yday);
  if (settings.checkAutomatically && due) {
    // Nothing is offered over an update the boot check has yet to confirm.
    TrialInfo trial;
    for (int i = 0; i < 36 && SystemState::ReadTrial(trial) == B_OK; i++) snooze(5000000);
    SystemState state;
    if (!trial.exists && state.Load() == B_OK && state.RunningLatest() &&
        !state.RestartPending()) {
      Updater updater;
      Feed feed;
      // An address or a name server may still be on its way.
      for (int attempt = 0; attempt < 3; attempt++) {
        if (attempt > 0) snooze(15000000);
        result = updater.Check(feed, error);
        if (result == B_OK || result == B_ENTRY_NOT_FOUND || result == B_NOT_SUPPORTED ||
            result == B_MISMATCHED_VALUES)
          break;
      }
      if (result != B_OK)
        Updater::Log("could not check for a new release: %s", error.String());
      else if (feed.Latest() != nullptr && updater.IsNewer(*feed.Latest()))
        notify("air/OS update available",
               BString().SetToFormat(
                   "%s is available. Open Bento to see what changed and to install it.",
                   Release::TitleForVersion(feed.Latest()->version).String()));
    }
  }
  caml_acquire_runtime_system();
  CAMLreturn(outcome_of(result, error, false));
}

}  // extern "C"

#else

#pragma message("Bento: built for Haiku, without air/OS's own updates")

extern "C" {
#include "elsewhere_stubs.c"
}

#endif
