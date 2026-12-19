// What the engine is off air/OS, where there is nothing to call: Bento links,
// and a call says so. System_update.on_airos is asked before any is made.

#include <caml/fail.h>
#include <caml/mlvalues.h>

#define NOT_HERE(name) \
  value name(value unused) { caml_failwith(#name ": only on air/OS"); }

value system_update_on_airos(value unused) { return Val_false; }

NOT_HERE(system_update_cancel)
NOT_HERE(system_update_progress)
NOT_HERE(system_update_read)
NOT_HERE(system_update_check)
NOT_HERE(system_update_install)
NOT_HERE(system_update_go_back)
NOT_HERE(system_update_retry)
NOT_HERE(system_update_keep)
NOT_HERE(system_update_discard)
NOT_HERE(system_update_restart)
NOT_HERE(system_update_settings)
NOT_HERE(system_update_set_settings)
NOT_HERE(system_update_boot_check)
NOT_HERE(system_update_daily_check)
