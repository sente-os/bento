module Package_kit = Guitype_haiku.Package_kit
module D = Decision

let show : D.t -> string = function
  | Go -> "go"
  | Refuse why -> "refuse: " ^ why
  | Ask { text; keep; go; grave } ->
      Printf.sprintf "ask%s: %s [%s] [%s]"
        (if grave then " gravely" else "")
        text keep go

let check label expected ?(on_airos = true) ?(ask = false) change names ~install
    ~uninstall =
  Alcotest.(check string)
    label expected
    (show (D.make ~on_airos ~ask change names { install; uninstall }))

let installs () =
  check "with what it needs" "go" Install [ "a" ] ~install:[ "a"; "lib" ]
    ~uninstall:[];
  check "updating another on the way" "go" Install [ "a" ]
    ~install:[ "a"; "lib" ] ~uninstall:[ "lib" ];
  check "taking another away"
    "ask gravely: For a to be installed, b and c must be uninstalled. [Cancel] \
     [Uninstall]"
    Install [ "a" ] ~install:[ "a" ] ~uninstall:[ "b"; "c" ]

let updates () =
  check "in place" "go" Update [ "a" ] ~install:[ "a" ] ~uninstall:[ "a" ];
  check "Bento itself" "go" Update [ "bento" ] ~install:[ "bento" ]
    ~uninstall:[ "bento" ];
  check "taking another away"
    "ask gravely: For a and b to be updated, c must be uninstalled. [Cancel] \
     [Uninstall]"
    Update [ "a"; "b" ] ~install:[ "a"; "b" ] ~uninstall:[ "a"; "b"; "c" ];
  check "never the system's own"
    "refuse: a and haiku cannot be updated: that would replace haiku, which \
     only an update of the system does."
    Update [ "a"; "haiku" ] ~install:[ "a"; "haiku" ]
    ~uninstall:[ "a"; "haiku" ];
  check "nor along with another"
    "refuse: a cannot be updated: that would replace haiku_loader, which only \
     an update of the system does."
    Update [ "a" ] ~install:[ "a"; "haiku_loader" ]
    ~uninstall:[ "a"; "haiku_loader" ];
  check "but on Haiku, where it is packages" "go" ~on_airos:false Update
    [ "haiku"; "haiku_loader" ]
    ~install:[ "haiku"; "haiku_loader" ]
    ~uninstall:[ "haiku"; "haiku_loader" ];
  check "though never to take it away"
    "refuse: a cannot be updated: that would uninstall haiku." ~on_airos:false
    Update [ "a" ] ~install:[ "a" ] ~uninstall:[ "a"; "haiku" ]

let uninstalls () =
  check "alone" "go" Uninstall [ "a" ] ~install:[] ~uninstall:[ "a" ];
  check "alone, from a card" "ask: Uninstall a? [Cancel] [Uninstall]" ~ask:true
    Uninstall [ "a" ] ~install:[] ~uninstall:[ "a" ];
  check "with one that needs it"
    "ask gravely: b needs a, so uninstalling a uninstalls b too. [Keep a] \
     [Uninstall both]"
    Uninstall [ "a" ] ~install:[] ~uninstall:[ "b"; "a" ];
  check "with several"
    "ask gravely: b and c need a, so uninstalling a uninstalls them too. [Keep \
     a] [Uninstall all 3]"
    Uninstall [ "a" ] ~install:[] ~uninstall:[ "a"; "b"; "c" ]

let check_kept () =
  check "asked for" "refuse: haiku cannot be uninstalled: the system needs it."
    Uninstall [ "haiku" ] ~install:[] ~uninstall:[ "haiku" ];
  check "taken along"
    "refuse: zlib cannot be uninstalled: that would uninstall bento." Uninstall
    [ "zlib" ] ~install:[] ~uninstall:[ "bento"; "zlib" ];
  check "by an install"
    "refuse: a cannot be installed: that would uninstall haiku." Install [ "a" ]
    ~install:[ "a" ] ~uninstall:[ "haiku" ]

let kept = [ "bento"; "haiku"; "haiku_loader" ]

let buttons () =
  let check expected name =
    Alcotest.(check bool) name expected (D.can_uninstall name)
  in
  List.iter (check false) kept;
  List.iter (check true) [ "weather"; "haiku_devel"; "wpa_supplicant"; "" ];
  check_kept ()

(* Whatever the change, and wherever in a plan one of these is. *)
let never =
  let open QCheck2 in
  let name = Gen.oneof_list ([ "a"; "b"; "c" ] @ kept) in
  let names = Gen.list_size (Gen.int_range 0 6) name in
  let change = Gen.oneof_list [ Package_kit.Install; Uninstall; Update ] in
  Test.make ~name:"nothing that is kept ever goes" ~count:2000
    Gen.(tup4 bool change names (tup2 names names))
    (fun (ask, change, asked, (install, uninstall)) ->
      let goes =
        List.exists
          (fun k -> List.mem k uninstall && not (List.mem k install))
          kept
      in
      match D.make ~on_airos:true ~ask change asked { install; uninstall } with
      | Refuse _ -> true
      | Go | Ask _ -> not goes)

let offered () =
  let can name status =
    let entry : Catalogue.entry =
      {
        package = { (Fake_computer.package "a") with name };
        source = Local;
        status;
        kind = Tool;
        listed_as = None;
        categories = [];
      }
    in
    List.map
      (fun change -> D.can change entry)
      [ Package_kit.Install; Update; Uninstall ]
  in
  let check = Alcotest.(check (list bool)) in
  check "not installed" [ true; false; false ] (can "a" Available);
  check "installed" [ false; false; true ]
    (can "a" (Installed { version = "1-1" }));
  check "with a newer one" [ false; true; true ]
    (can "a" (Updatable { installed = "1-1" }));
  check "Bento, never uninstalled" [ false; true; false ]
    (can "bento" (Updatable { installed = "1-1" }))

let () =
  Alcotest.run "decision"
    [
      ( "a plan",
        [
          Alcotest.test_case "to install" `Quick installs;
          Alcotest.test_case "to update" `Quick updates;
          Alcotest.test_case "that takes what is kept" `Quick buttons;
          Alcotest.test_case "to uninstall" `Quick uninstalls;
          QCheck_alcotest.to_alcotest never;
        ] );
      ("an entry", [ Alcotest.test_case "what it offers" `Quick offered ]);
    ]
