// What Package Kit is off Haiku, where there is nothing to call: it links, so the
// Mac builds, lints and tests all that needs no Haiku, and a call says so. A
// stub missing here is an error as a program links.

#include <caml/fail.h>
#include <caml/mlvalues.h>

#define NOT_HERE(name) \
  value name(value unused) { caml_failwith(#name ": only on Haiku"); }

NOT_HERE(package_kit_repositories)
NOT_HERE(package_kit_installed)
NOT_HERE(package_kit_files)
NOT_HERE(package_kit_refresh)
NOT_HERE(package_kit_add_repository)
NOT_HERE(package_kit_drop_repository)
NOT_HERE(package_kit_compare_versions)
NOT_HERE(package_kit_change_start)
NOT_HERE(package_kit_change_poll)
NOT_HERE(package_kit_change_decide)
NOT_HERE(package_kit_change_finish)
