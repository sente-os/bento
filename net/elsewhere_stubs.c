// Net off Haiku, where there is nothing to call: it links, so the Mac builds,
// lints and tests all that needs no Haiku, and a call says so.

#include <caml/fail.h>
#include <caml/mlvalues.h>

value net_fetch(value url, value file) { caml_failwith("net_fetch: only on Haiku"); }
