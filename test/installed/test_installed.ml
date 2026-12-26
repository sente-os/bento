(* Bento as a person meets it once installed: an app is searched for, installed
   and uninstalled, from the store. *)

let program = "/boot/system/apps/Bento"
let signature = "application/x-vnd.sente-bento"

let until ~mono_clock ~seconds what is_so =
  let rec look () =
    if not (is_so ()) then (
      Eio.Time.Mono.sleep_span mono_clock Mtime.Span.(200 * ms);
      look ())
  in
  match
    Eio.Time.Timeout.run
      (Eio.Time.Timeout.v mono_clock Mtime.Span.(seconds * s))
      (fun () -> Ok (look ()))
  with
  | Ok () -> ()
  | Error `Timeout -> Alcotest.failf "not so in %d seconds: %s" seconds what

let quit hey running =
  (match Hey.ask hey signature "quit" with
  | Ok _ -> ()
  | Error e -> Alcotest.failf "asked to quit: %s" (Hey.error_to_string e));
  Eio.Process.await_exn running

(* Run so that it says on stderr what each of its controls shows: guitype's
   GUI_TRACE. *)
let start ~sw ~process_mgr ~said arguments =
  Eio.Process.spawn ~sw process_mgr
    ~env:(Array.append [| "GUI_TRACE=1" |] (Unix.environment ()))
    ~stderr:(Eio.Flow.buffer_sink said)
    (program :: arguments)

(* On the machine's own keyboard: sente-os/packages' vm/run.sh presses what a
   line that begins so names, in QEMU's words. *)
let press keys = Printf.printf "press %s\n%!" (String.concat " " keys)

(* What Bento said, by line: a control has a line as it is made, "12 label",
   and one for each text it is given, "12 text \"Cally\"". *)
let lines said = String.split_on_char '\n' (Buffer.contents said)

(* The last control given this text. *)
let named said text =
  List.fold_left
    (fun before line ->
      match
        Scanf.sscanf_opt line "%d text %S%!" (fun id given -> (id, given))
      with
      | Some (id, given) when String.equal given text -> Some id
      | Some _ | None -> before)
    None (lines said)

(* The card of the app this label is on, made just after it. *)
let card said label =
  let rec after = function
    | [] -> None
    | line :: rest ->
        if String.equal line (Printf.sprintf "%d label" label) then
          List.find_map
            (fun line -> Scanf.sscanf_opt line "%d item%!" Fun.id)
            rest
        else after rest
  in
  after (lines said)

let click hey control =
  match
    Hey.ask hey signature
      (Printf.sprintf
         "GuiE Window Bento with gui:id=int32(%d) and gui:kind=int32(0)" control)
  with
  | Ok _ -> ()
  | Error e -> Alcotest.failf "a click: %s" (Hey.error_to_string e)

let installs ~hey ~process_mgr ~mono_clock () =
  Eio.Switch.run @@ fun sw ->
  let until = until ~mono_clock ~seconds:90
  and said = Buffer.create 65536
  and app = "/boot/system/apps/Cally" in
  Alcotest.(check bool) "Cally is not there yet" false (Sys.file_exists app);
  let bento = start ~sw ~process_mgr ~said [] in
  (* Clicked once it shows, which may be a while after it is asked for. *)
  let click_on what find =
    until what (fun () -> Option.is_some (find ()));
    Option.iter (click hey) (find ())
  in
  until "it shows" (fun () ->
      match Hey.ask hey signature "get Hidden of Window Bento" with
      | Ok (Some (Bool hidden)) -> not hidden
      | Ok _ | Error _ -> false);
  press [ "c"; "a"; "l"; "l"; "y" ];
  until "the search has what was typed" (fun () ->
      Option.is_some (named said "cally"));
  click_on "the search finds Cally" (fun () ->
      Option.bind (named said "Cally") (card said));
  click_on "its page offers to install it" (fun () -> named said "Install");
  until "it is installed" (fun () -> Sys.file_exists app);
  click_on "its page offers to uninstall it" (fun () -> named said "Uninstall");
  until "it is gone" (fun () -> not (Sys.file_exists app));
  quit hey bento

let () =
  Eio_main.run @@ fun env ->
  let process_mgr = Eio.Stdenv.process_mgr env
  and mono_clock = Eio.Stdenv.mono_clock env in
  let hey = Hey.create ~process_mgr ~mono_clock in
  Alcotest.run "Bento, installed"
    [
      ( "an app",
        [
          Alcotest.test_case "is installed and uninstalled" `Quick
            (installs ~hey ~process_mgr ~mono_clock);
        ] );
    ]
