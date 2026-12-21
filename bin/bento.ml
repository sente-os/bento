(* The program: Bento's window, on this computer. *)

module Package_kit = Guitype_haiku.Package_kit

let src = Logs.Src.create "bento" ~doc:"Bento, the program"

module L = (val Logs.src_log src : Logs.LOG)

let folder which =
  match Guitype.Files.folder which with
  | Ok path -> path
  | Error e ->
      L.err (fun m ->
          m "Bento could not start: %s" (Guitype.Files.error_to_string e));
      exit 1

(* Bento was Software: what it kept comes along, once, each thing that Bento
   has not made yet. *)
let keep_software_files () =
  let settings = folder Settings and data = folder Data in
  List.iter
    (fun (folder, kept) ->
      let before = Filename.concat folder ("Software" ^ kept)
      and after = Filename.concat folder ("Bento" ^ kept) in
      if Sys.file_exists before && not (Sys.file_exists after) then
        match Sys.rename before after with
        | () -> ()
        | exception Sys_error why ->
            L.warn (fun m ->
                m "Software's %s could not become Bento's: %s" before why))
    [
      (settings, " settings"); (data, ""); ("/boot/system/non-packaged/data", "");
    ]

(* Where an update puts the new one, whichever this is. *)
let installed = "/boot/system/apps/Bento"

let () =
  Guitype.Log.setup ();
  keep_software_files ();
  let reopening = ref false in
  let reopen () =
    reopening := true;
    Guitype.App.quit ()
  in
  let about =
    {
      Guitype.App.name = "Bento";
      version = "0.3.0";
      description = "Finds, installs and updates apps and tools.";
      maker = "Sente";
      since = 2026;
    }
  in
  ( Eio_main.run @@ fun env ->
    Eio.Switch.run @@ fun sw ->
    let mono_clock = Eio.Stdenv.mono_clock env in
    let web =
      Guitype_web.create ~sw ~net:(Eio.Stdenv.net env) ~mono_clock ~about
    in
    let computer =
      Bento_screens.Computer.this ~mono_clock ~web
        ~depot:(Filename.concat (folder Cache) "Bento/Depot")
        ~reopen
    in
    let result =
      match computer.packages.load () with
      | Error e -> Error (Package_kit.error_to_string e)
      | Ok (repositories, entries) -> (
          match
            Guitype.App.run ~id:"application/x-vnd.sente-bento" ~about
              (fun () ->
                Bento_screens.Browser.make computer ~repositories ~entries ())
          with
          | Ok () -> Ok ()
          | Error e -> Error (Guitype.App.error_to_string e))
    in
    match result with
    | Ok () -> ()
    | Error message ->
        L.err (fun m -> m "Bento could not start: %s" message);
        exit 1 );
  if !reopening then Unix.execv installed [| installed |]
