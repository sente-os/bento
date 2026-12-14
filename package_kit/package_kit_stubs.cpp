// Package Kit's catalogue as OCaml values. Everything is read into C++ first
// with the runtime let go, since a repository cache is a file read, and turned
// into OCaml values at the end.

#include <package/PackageInfo.h>
#include <package/PackageInfoSet.h>
#include <package/PackageResolvable.h>
#include <package/PackageRoster.h>
#include <package/PackageVersion.h>
#include <package/RepositoryCache.h>
#include <package/RepositoryConfig.h>
#include <StringList.h>

#include <string.h>

#include <string>
#include <vector>

extern "C" {
#include <caml/alloc.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>
#include <caml/threads.h>
}

using namespace BPackageKit;

namespace {

struct Package {
  std::string name, version, summary, description;
  std::vector<std::string> urls;
  std::vector<std::string> provides;
  std::vector<std::string> copyrights;
  std::vector<std::string> licenses;
};

struct Repository {
  std::string name, base_url, identifier;
  std::vector<Package> packages;
};

Package package_of(const BPackageInfo& info) {
  Package p{info.Name().String(), info.Version().ToString().String(), info.Summary().String(),
            info.Description().String(), {}, {}};
  const BStringList& urls = info.URLList();
  for (int32 i = 0; i < urls.CountStrings(); i++) p.urls.push_back(urls.StringAt(i).String());
  const auto& provides = info.ProvidesList();
  for (int32 i = 0; i < provides.CountItems(); i++)
    p.provides.push_back(provides.ItemAt(i)->Name().String());
  const BStringList& copyrights = info.CopyrightList();
  for (int32 i = 0; i < copyrights.CountStrings(); i++)
    p.copyrights.push_back(copyrights.StringAt(i).String());
  const BStringList& licenses = info.LicenseList();
  for (int32 i = 0; i < licenses.CountStrings(); i++)
    p.licenses.push_back(licenses.StringAt(i).String());
  return p;
}

bool add_package(void* context, const BPackageInfo& info) {
  static_cast<std::vector<Package>*>(context)->push_back(package_of(info));
  return true;
}

std::string failure(const char* what, status_t status) {
  return std::string(what) + ": " + strerror(status);
}

// Into OCaml. Every field's value is made before the block that holds it:
// an allocation may move a block, so none is allocated between taking a
// block's address and storing into it.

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

// Package_kit.package, field by field.
value package_value(const Package& p) {
  CAMLparam0();
  CAMLlocal5(name, version, summary, description, urls);
  CAMLlocal4(provides, copyrights, licenses, record);
  name = caml_copy_string(p.name.c_str());
  version = caml_copy_string(p.version.c_str());
  summary = caml_copy_string(p.summary.c_str());
  description = caml_copy_string(p.description.c_str());
  urls = string_list(p.urls);
  provides = string_list(p.provides);
  copyrights = string_list(p.copyrights);
  licenses = string_list(p.licenses);
  record = caml_alloc_small(8, 0);
  Field(record, 0) = name;
  Field(record, 1) = version;
  Field(record, 2) = summary;
  Field(record, 3) = description;
  Field(record, 4) = urls;
  Field(record, 5) = provides;
  Field(record, 6) = copyrights;
  Field(record, 7) = licenses;
  CAMLreturn(record);
}

value package_list(const std::vector<Package>& packages) {
  CAMLparam0();
  CAMLlocal2(list, item);
  list = Val_emptylist;
  for (auto p = packages.rbegin(); p != packages.rend(); ++p) {
    item = package_value(*p);
    list = cons(item, list);
  }
  CAMLreturn(list);
}

// Package_kit.repository, field by field.
value repository_list(const std::vector<Repository>& repositories) {
  CAMLparam0();
  CAMLlocal5(list, name, base_url, packages, record);
  CAMLlocal1(identifier);
  list = Val_emptylist;
  for (auto r = repositories.rbegin(); r != repositories.rend(); ++r) {
    name = caml_copy_string(r->name.c_str());
    base_url = caml_copy_string(r->base_url.c_str());
    identifier = caml_copy_string(r->identifier.c_str());
    packages = package_list(r->packages);
    record = caml_alloc_small(4, 0);
    Field(record, 0) = name;
    Field(record, 1) = base_url;
    Field(record, 2) = identifier;
    Field(record, 3) = packages;
    list = cons(record, list);
  }
  CAMLreturn(list);
}

value result(bool ok, value v) {
  CAMLparam1(v);
  CAMLlocal1(r);
  r = caml_alloc_small(1, ok ? 0 : 1);
  Field(r, 0) = v;
  CAMLreturn(r);
}

}  // namespace

extern "C" {

value package_kit_repositories(value unit) {
  CAMLparam1(unit);
  CAMLlocal1(v);
  std::vector<Repository> repositories;
  std::string error;
  caml_release_runtime_system();
  BPackageRoster roster;
  BStringList names;
  status_t status = roster.GetRepositoryNames(names);
  if (status != B_OK) error = failure("reading the repositories", status);
  for (int32 i = 0; error.empty() && i < names.CountStrings(); i++) {
    const BString& name = names.StringAt(i);
    Repository repository{name.String(), "", "", {}};
    BRepositoryConfig config;
    if (roster.GetRepositoryConfig(name, &config) == B_OK) {
      repository.base_url = config.BaseURL().String();
      repository.identifier = config.Identifier().String();
    }
    // A repository not yet fetched has no cache, and so no packages.
    BRepositoryCache cache;
    if (roster.GetRepositoryCache(name, &cache) == B_OK) {
      status = cache.GetPackageInfos(add_package, &repository.packages);
      if (status != B_OK) error = failure(("reading the cache of " + repository.name).c_str(), status);
    }
    repositories.push_back(std::move(repository));
  }
  caml_acquire_runtime_system();
  if (!error.empty()) {
    v = caml_copy_string(error.c_str());
    CAMLreturn(result(false, v));
  }
  v = repository_list(repositories);
  CAMLreturn(result(true, v));
}

value package_kit_compare_versions(value a, value b) {
  CAMLparam2(a, b);
  BPackageVersion first(BString(String_val(a)));
  BPackageVersion second(BString(String_val(b)));
  int order = first.Compare(second);
  CAMLreturn(Val_int(order < 0 ? -1 : order > 0 ? 1 : 0));
}

// Those of the files that are packages.
value package_kit_files(value files) {
  CAMLparam1(files);
  std::vector<std::string> paths;
  for (value l = files; l != Val_emptylist; l = Field(l, 1))
    paths.push_back(String_val(Field(l, 0)));
  std::vector<Package> packages;
  caml_release_runtime_system();
  for (auto& path : paths) {
    BPackageInfo info;
    if (info.ReadFromPackageFile(path.c_str()) == B_OK && info.InitCheck() == B_OK)
      packages.push_back(package_of(info));
  }
  caml_acquire_runtime_system();
  CAMLreturn(package_list(packages));
}

value package_kit_installed(value unit) {
  CAMLparam1(unit);
  CAMLlocal1(v);
  std::vector<Package> packages;
  std::string error;
  caml_release_runtime_system();
  BPackageRoster roster;
  for (auto location : {B_PACKAGE_INSTALLATION_LOCATION_SYSTEM, B_PACKAGE_INSTALLATION_LOCATION_HOME}) {
    BPackageInfoSet infos;
    status_t status = roster.GetActivePackages(location, infos);
    if (status != B_OK) {
      error = failure("reading the installed packages", status);
      break;
    }
    BPackageInfoSet::Iterator it = infos.GetIterator();
    while (it.HasNext()) packages.push_back(package_of(*it.Next()));
  }
  caml_acquire_runtime_system();
  if (!error.empty()) {
    v = caml_copy_string(error.c_str());
    CAMLreturn(result(false, v));
  }
  v = package_list(packages);
  CAMLreturn(result(true, v));
}

}  // extern "C"
