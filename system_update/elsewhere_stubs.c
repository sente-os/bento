// What the engine is off Haiku, where there is nothing to call: it links, so
// the Mac builds and lints Bento, and a call says so.

#include <caml/fail.h>
#include <caml/mlvalues.h>

#define NOT_HERE(name) \
  value name(value unused) { caml_failwith(#name ": only on Haiku"); }

NOT_HERE(system_update_cancel)
NOT_HERE(system_update_progress)
NOT_HERE(system_update_read)
NOT_HERE(system_update_check)
NOT_HERE(system_update_install)
NOT_HERE(system_update_go_back)
NOT_HERE(system_update_retry)
NOT_HERE(system_update_keep)
NOT_HERE(system_update_restart)
NOT_HERE(system_update_settings)
NOT_HERE(system_update_set_settings)
NOT_HERE(system_update_boot_check)
NOT_HERE(system_update_daily_check)
