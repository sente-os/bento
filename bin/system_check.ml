(* What launch_daemon runs for air/OS's updates (package/bento.launch).
   A program of its own, as Bento runs once only: run as these, it could
   not be opened meanwhile. *)

let () =
  let check =
    match Sys.argv with
    | [| _; "--boot" |] -> Some System_update.boot_check
    | [| _; "--daily" |] -> Some System_update.daily_check
    | _ -> None
  in
  match check with
  | None ->
      prerr_endline "system_check: --boot or --daily";
      exit 2
  | Some check -> (
      match check () with
      | Ok () -> ()
      | Error e ->
          prerr_endline ("system_check: " ^ System_update.error_to_string e);
          exit 1)
