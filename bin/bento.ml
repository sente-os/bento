(* The program: Bento's window, on this computer. *)

(* Bento was Software: what it kept comes along, once, each thing that Bento
   has not made yet. *)
let keep_software_files () =
  let settings = Guitype.Haiku.Folder.find Settings
  and data = Guitype.Haiku.Folder.find Data in
  List.iter
    (fun (folder, kept) ->
      let before = Filename.concat folder ("Software" ^ kept)
      and after = Filename.concat folder ("Bento" ^ kept) in
      if Sys.file_exists before && not (Sys.file_exists after) then
        match Sys.rename before after with
        | () -> ()
        | exception Sys_error why ->
            prerr_endline ("Software's files could not become Bento's: " ^ why))
    [
      (settings, " settings"); (data, ""); ("/boot/system/non-packaged/data", "");
    ]

(* Its rule is the name of a zip's first entry (Remix.to_string). *)
let install_file_type () =
  match
    Guitype.Haiku.File_type.install "application/x-vnd.sente-remix"
      ~description:"Remix" ~long_description:"A system to apply with Bento"
      ~app:"application/x-vnd.sente-bento" ~rule:{|1.0 [30] ("remix.json")|}
      ~attributes:[] ()
  with
  | Ok () -> ()
  | Error e ->
      prerr_endline
        ("Bento could not install its file type: "
        ^ Guitype.Haiku.error_to_string e)

let () =
  keep_software_files ();
  Eio_main.run @@ fun env ->
  let computer =
    Bento_screens.Computer.this ~mono_clock:(Eio.Stdenv.mono_clock env)
  in
  let result =
    match computer.packages.load () with
    | Error e -> Error (Package_kit.error_to_string e)
    | Ok (repositories, entries) -> (
        let about =
          {
            Guitype.App.name = "Bento";
            version = "0.1.0";
            description = "Finds, installs and updates apps and tools.";
            maker = "Sente";
            since = 2026;
          }
        in
        match
          Guitype.App.run ~id:"application/x-vnd.sente-bento" ~about (fun () ->
              install_file_type ();
              Bento_screens.Browser.make computer ~repositories ~entries ())
        with
        | Ok () -> Ok ()
        | Error e -> Error (Guitype.App.error_to_string e))
  in
  match result with
  | Ok () -> ()
  | Error message ->
      prerr_endline message;
      exit 1
