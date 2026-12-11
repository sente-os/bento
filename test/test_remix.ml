let remix : Remix.t =
  {
    id = "0b6f5c1e-6d0e-4c39-9d0c-2f7f3c1b9a54";
    revision = 3;
    name = "Roman's air/OS";
    author = "Roman";
    description = "Less clutter,\na correct clock.";
    icon = None;
    preview = Some "a screenshot";
    uninstall = [ "airtime"; "airtop" ];
    install = [ { package = "timesync"; repository = "Sente" } ];
    unsupported = [];
  }

let zip files =
  List.fold_left
    (fun archive (path, bytes) ->
      let ( let* ) = Result.bind in
      let* archive = archive in
      let* file = Zipc.File.deflate_of_binary_string bytes in
      let* member = Zipc.Member.make ~path (File file) in
      Ok (Zipc.add member archive))
    (Ok Zipc.empty) files
  |> Fun.flip Result.bind Zipc.to_binary_string
  |> function
  | Ok bytes -> bytes
  | Error why -> Alcotest.fail why

let outcome = function
  | Ok (_ : Remix.t) -> "read"
  | Error e -> Remix.error_to_string e

let reads label expected ?(files = []) recipe =
  Alcotest.(check string)
    label expected
    (outcome (Remix.of_string (zip (("remix.json", recipe) :: files))))

let with_ more =
  Printf.sprintf {|{"format":1,"id":"a","revision":1,"name":"A"%s}|} more

let written (r : Remix.t) =
  match Remix.to_string r with
  | Ok bytes -> bytes
  | Error e -> Alcotest.fail (Remix.error_to_string e)

let round_trip () =
  let remix = { remix with icon = Some "an icon" } in
  match Remix.of_string (written remix) with
  | Error e -> Alcotest.fail (Remix.error_to_string e)
  | Ok r ->
      Alcotest.(check (option string)) "its icon" remix.icon r.icon;
      Alcotest.(check string) "the same" (written remix) (written r)

(* By which the system knows the type. *)
let first () =
  Alcotest.(check string)
    "at byte 30" "remix.json"
    (String.sub (written remix) 30 10)

let least () =
  reads "the least" "read" (with_ "");
  reads "what it does not know" "read" (with_ {|,"more":[1]|})

let refused () =
  let unreadable = "The file is not a remix, or is damaged." in
  let bad part = Printf.sprintf "The remix's %s is not valid." part in
  Alcotest.(check string) "empty" unreadable (outcome (Remix.of_string ""));
  Alcotest.(check string)
    "cut short" unreadable
    (outcome (Remix.of_string (String.sub (written remix) 0 100)));
  Alcotest.(check string)
    "without a recipe" unreadable
    (outcome (Remix.of_string (zip [ ("other", "") ])));
  reads "not JSON" unreadable "{";
  reads "a list" unreadable "[]";
  reads "later" "The remix needs a newer Bento."
    {|{"format":2,"id":"a","revision":1,"name":"A"}|};
  reads "no name" (bad "name") {|{"format":1,"id":"a","revision":1}|};
  reads "an escape" (bad "author") (with_ {|,"author":"\u001b[2J"|});
  reads "a path" (bad "list of packages") (with_ {|,"uninstall":["../x"]|});
  reads "both ways" (bad "list of packages")
    (with_ {|,"uninstall":["a"],"install":[{"package":"a","repository":"S"}]|});
  reads "from nowhere"
    (bad "list of packages to install")
    (with_ {|,"install":[{"package":"a"}]|});
  reads "a picture it has not"
    (bad "picture ../../etc/x")
    (with_ {|,"preview":"../../etc/x"|})

let too_large () =
  let large = "The remix is too large." in
  reads "unpacked" large
    ~files:[ ("bomb", String.make (11 * 1024 * 1024) 'a') ]
    (with_ "");
  reads "its recipe" large
    (with_ (",\"more\":\"" ^ String.make 70_000 'a' ^ "\""));
  Alcotest.(check bool)
    "not written" true
    (Result.is_error
       (Remix.to_string
          { remix with preview = Some (String.make (11 * 1024 * 1024) 'a') }))

(* Of a later version's, what this one knows is kept. *)
let unsupported () =
  let names label expected more =
    match Remix.of_string (zip [ ("remix.json", with_ more) ]) with
    | Ok r -> Alcotest.(check (list string)) label expected r.unsupported
    | Error e -> Alcotest.fail (Remix.error_to_string e)
  in
  names "a setting" [ "colours" ] {|,"settings":{"colours":{}}|};
  names "a part" [ "hidden" ] {|,"hidden":["Chart"]|};
  names "a look, which an earlier one wrote" []
    {|,"settings":{"wallpaper":{"picture":"gone.jpg"},"colors":1}|}

(* Every format's file is read, for ever: these are never edited. *)
let sample_1 () =
  match
    Remix.of_string
      (In_channel.with_open_bin "samples/format-1.remix" In_channel.input_all)
  with
  | Error e -> Alcotest.fail (Remix.error_to_string e)
  | Ok r ->
      Alcotest.(check string)
        "the same"
        (written
           {
             remix with
             description = "Less clutter, our apps, a correct clock.";
             preview = Some "preview";
           })
        (written r)

let never_raises =
  QCheck.Test.make ~name:"any recipe is read or refused" ~count:500
    QCheck.string (fun recipe ->
      match Remix.of_string (zip [ ("remix.json", recipe) ]) with
      | Ok _ | Error _ -> true)

let damaged =
  let whole = written remix in
  QCheck.Test.make ~name:"any damage is read or refused" ~count:500
    QCheck.(pair (int_bound (String.length whole - 1)) char)
    (fun (at, c) ->
      let bytes = Bytes.of_string whole in
      Bytes.set bytes at c;
      match Remix.of_string (Bytes.to_string bytes) with
      | Ok _ | Error _ -> true)

(* Once an exception of zipc's. *)
let damaged_inside () =
  let bytes = Bytes.of_string (written remix) in
  Bytes.set bytes 82 '\143';
  Alcotest.(check string)
    "refused" "The file is not a remix, or is damaged."
    (outcome (Remix.of_string (Bytes.to_string bytes)))

let () =
  let case name f = Alcotest.test_case name `Quick f in
  Alcotest.run "remix"
    [
      ( "file",
        [
          case "round trip" round_trip;
          case "its recipe first" first;
          case "the least" least;
          case "refused" refused;
          case "too large" too_large;
          case "unsupported" unsupported;
          case "format 1" sample_1;
          case "damaged inside" damaged_inside;
          QCheck_alcotest.to_alcotest never_raises;
          QCheck_alcotest.to_alcotest damaged;
        ] );
    ]
