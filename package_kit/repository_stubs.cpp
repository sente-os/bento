// Adding, dropping and refreshing a repository, as pkgman's add-repo,
// drop-repo and refresh do: Package Kit's public requests, run to their end
// on the calling thread with the OCaml runtime released, so OCaml calls them
// from a system thread of its own.

#include <package/AddRepositoryRequest.h>
#include <package/Context.h>
#include <package/DropRepositoryRequest.h>
#include <package/PackageRoster.h>
#include <package/RefreshRepositoryRequest.h>
#include <package/RepositoryConfig.h>

#include <string.h>

#include <string>

extern "C" {
#include <caml/alloc.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>
#include <caml/threads.h>
}

namespace {

using namespace BPackageKit;

// What the user asked for is what they want: a request that asks says yes.
struct Yes : BDecisionProvider {
  bool YesNoDecisionNeeded(const BString&, const BString&, const BString&, const BString&,
                           const BString&) override {
    return true;
  }
};

// Bento shows a request's end, not its jobs.
struct Unheard : BSupportKit::BJobStateListener {};

std::string failure(const std::string& what, status_t status) {
  return what + ": " + strerror(status);
}

std::string run(BRequest& request, const std::string& what) {
  status_t status = request.InitCheck();
  if (status == B_OK) status = request.Process();
  return status == B_OK ? "" : failure(what, status);
}

std::string refresh(const BContext& context, const BString& name) {
  BPackageRoster roster;
  BRepositoryConfig config;
  status_t status = roster.GetRepositoryConfig(name, &config);
  if (status != B_OK) return failure(std::string("reading ") + name.String(), status);
  BRefreshRepositoryRequest request(context, config);
  return run(request, std::string("refreshing ") + name.String());
}

value result(const std::string& error, value ok) {
  CAMLparam1(ok);
  CAMLlocal2(r, v);
  if (error.empty()) {
    r = caml_alloc_small(1, 0);
    Field(r, 0) = ok;
  } else {
    v = caml_copy_string(error.c_str());
    r = caml_alloc_small(1, 1);
    Field(r, 0) = v;
  }
  CAMLreturn(r);
}

}  // namespace

extern "C" {

value package_kit_refresh(value name) {
  CAMLparam1(name);
  BString repository(String_val(name));
  caml_release_runtime_system();
  std::string error;
  {
    Yes yes;
    Unheard unheard;
    BContext context(yes, unheard);
    error = refresh(context, repository);
  }
  caml_acquire_runtime_system();
  CAMLreturn(result(error, Val_unit));
}

// Added, a repository is refreshed, so its packages are there at once.
value package_kit_add_repository(value url) {
  CAMLparam1(url);
  CAMLlocal1(name);
  BString base_url(String_val(url));
  caml_release_runtime_system();
  std::string error;
  BString added;
  {
    Yes yes;
    Unheard unheard;
    BContext context(yes, unheard);
    AddRepositoryRequest request(context, base_url, false);
    error = run(request, std::string("adding ") + base_url.String());
    if (error.empty()) {
      added = request.RepositoryName();
      error = refresh(context, added);
    }
  }
  caml_acquire_runtime_system();
  name = caml_copy_string(added.String());
  CAMLreturn(result(error, name));
}

value package_kit_drop_repository(value name) {
  CAMLparam1(name);
  BString repository(String_val(name));
  caml_release_runtime_system();
  std::string error;
  {
    Yes yes;
    Unheard unheard;
    BContext context(yes, unheard);
    DropRepositoryRequest request(context, repository);
    error = run(request, std::string("removing ") + repository.String());
  }
  caml_acquire_runtime_system();
  CAMLreturn(result(error, Val_unit));
}

}  // extern "C"
