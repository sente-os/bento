module V = System_update.Version

let version ?(release = "b") ?(current = false) ?(running = false)
    ?(bootable = true) state : V.t =
  {
    state;
    title = release;
    revision = "";
    installed = "";
    release;
    current;
    running;
    bootable;
    failed = false;
  }

let states versions = List.map (fun (v : V.t) -> v.state) versions

let one_a_release () =
  let check name expected versions =
    Alcotest.(check (list string))
      name expected
      (states (V.one_a_release versions))
  in
  check "none" [] [];
  check "the newest of each" [ ""; "3" ]
    [
      version "" ~current:true ~running:true;
      version "4";
      version "3" ~release:"a";
      version "2" ~release:"a";
    ];
  check "and the one that runs" [ ""; "2" ]
    [ version "" ~current:true; version "3"; version "2" ~running:true ]

let name : V.condition -> string = function
  | Current -> "current"
  | Restart_needed -> "restart needed"
  | Did_not_start -> "did not start"
  | Cut_short -> "cut short"
  | Older -> "older"

let condition () =
  let check label expected ?(pending = false) ?(trial = false) ?(last_boot = "")
      versions =
    let running_current =
      not (List.exists (fun (v : V.t) -> v.running && not v.current) versions)
    in
    Alcotest.(check string)
      label expected
      (name
         (V.condition ~running_current ~restart_pending:pending ~trial
            ~last_boot versions))
  in
  let current = version "" ~current:true ~running:true in
  check "nothing goes on" "current" [ current ];
  check "a change waits" "restart needed" ~pending:true [ current ];
  let older =
    [ version "" ~current:true; version "1" ~release:"a" ~running:true ]
  in
  check "an older one asked for" "older" ~last_boot:"next" older;
  check "an older one chosen at the boot menu" "older" older;
  check "an update fell back" "did not start" ~trial:true ~last_boot:"fallback"
    older;
  check "an update was cut short" "cut short" ~trial:true ~last_boot:"recovery"
    older;
  check "its system package is gone" "cut short" ~last_boot:"fallback"
    [
      version "" ~current:true ~bootable:false;
      version "1" ~release:"a" ~running:true;
    ];
  let kept = [ version "" ~current:true; version "1" ~running:true ] in
  check "the one that runs is current again" "restart needed"
    ~last_boot:"fallback" kept;
  check "the update of one's own release is on trial" "did not start"
    ~trial:true ~last_boot:"fallback" kept

let () =
  Alcotest.run "system update"
    [
      ( "versions",
        [
          Alcotest.test_case "one a release" `Quick one_a_release;
          Alcotest.test_case "what the system is in the middle of" `Quick
            condition;
        ] );
    ]
