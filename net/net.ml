external fetch_blocking : string -> string -> (unit, string) result
  = "net_fetch"

let fetch ~url file =
  Eio_unix.run_in_systhread (fun () -> fetch_blocking url file)
