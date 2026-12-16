(* What launch_daemon runs for air/OS's updates (package/bento.launch).
   A program of its own, as Bento runs once only: run as these, it could
   not be opened meanwhile. *)

let src =
  Logs.Src.create "bento.system_update"
    ~doc:"Bento's checks of air/OS's updates"

module L = (val Logs.src_log src : Logs.LOG)

let () =
  Guitype.Log.setup ();
  let check =
    match Sys.argv with
    | [| _; "--boot" |] -> Some System_update.boot_check
    | [| _; "--daily" |] -> Some System_update.daily_check
    | _ -> None
  in
  match check with
  | None ->
      L.err (fun m -> m "system_check was run with neither --boot nor --daily");
      exit 2
  | Some check -> (
      match check () with
      | Ok () -> ()
      | Error e ->
          L.warn (fun m ->
              m "The system check could not be made: %s"
                (System_update.error_to_string e));
          exit 1)
