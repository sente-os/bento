(* What Bento does, with no window to ask it: each on a computer that is not
   there. *)

module W = Work.Packages
module F = Fake_computer
module Headless = Guitype.Headless

let far = ("far", "https://example.org")
let known = Alcotest.(result (list (pair string string)) string)
let done_ (c : F.computer) = List.rev c.done_

let check_done what expected c =
  Alcotest.(check (list string)) what expected (done_ c)

(* [f] is given how to let everything run until nothing more does. *)
let test name ?(with_ = fun _c -> ()) f =
  Alcotest.test_case name `Quick @@ fun () ->
  Eio_main.run @@ fun env ->
  let c = F.computer () in
  with_ c;
  let failed = ref [] in
  let clock = Eio.Stdenv.mono_clock env in
  let moment = Mtime.Span.(1 * ms) in
  let computer =
    F.make c ~wait:(fun _span -> Eio.Time.Mono.sleep_span clock moment)
  in
  let asks : W.asks =
    {
      go_on = (fun ~text:_ ~keep:_ ~go:_ ~grave:_ -> true);
      unsettled = (fun _system -> F.note c "unsettled");
      reopen = (fun () -> false);
      repository_failed = (fun e -> failed := e :: !failed);
    }
  in
  let made = ref None in
  Headless.run
    (fun () ->
      let repositories, entries =
        Result.fold ~ok:Fun.id ~error:(fun _ -> ([], [])) (F.load c ())
      in
      made := Some (W.make computer ~repositories ~entries ~asks))
    (fun t ->
      match !made with
      | None -> Alcotest.fail "nothing was made"
      | Some w ->
          let settle () =
            for _ = 1 to 10 do
              Headless.settle t;
              Eio.Time.Mono.sleep_span clock moment
            done
          in
          settle ();
          f w c ~settle ~failed)

let repository w name =
  match
    List.find_opt
      (fun (r : Catalogue.repository) -> String.equal r.name name)
      (W.repositories w)
  with
  | Some r -> r
  | None -> Alcotest.failf "no repository %s" name

let disabled_and_enabled =
  test "one disabled is kept, and enabled again" (fun w c ~settle ~failed:_ ->
      W.disable w (repository w "far");
      settle ();
      check_done "taken" [ "remove far" ] c;
      Alcotest.check known "kept" (Ok [ far ]) c.known;
      Alcotest.(check bool) "disabled" false (repository w "far").enabled;
      W.enable w (repository w "far");
      settle ();
      check_done "back" [ "remove far"; "add https://example.org" ] c)

let deleted =
  test "one deleted is forgotten"
    ~with_:(fun c -> c.known <- Ok [ far ])
    (fun w c ~settle ~failed:_ ->
      W.read_repositories w;
      W.delete w (repository w "far");
      settle ();
      check_done "taken" [ "remove far" ] c;
      Alcotest.check known "forgotten" (Ok []) c.known;
      Alcotest.(check int) "none left" 0 (List.length (W.repositories w)))

(* Haiku's own preferences keep theirs in the same file. *)
let left_when_unreadable =
  test "none is taken while the kept ones cannot be read"
    ~with_:(fun c -> c.known <- Error "it is damaged")
    (fun w c ~settle ~failed ->
      W.read_repositories w;
      W.disable w (repository w "far");
      settle ();
      W.delete w (repository w "far");
      settle ();
      check_done "nothing" [] c;
      Alcotest.(check int) "told each time" 2 (List.length !failed);
      Alcotest.(check bool)
        "nor still working" true
        (match W.repository_work w with
        | Idle -> true
        | Looking | Adding | Enabling _ | Disabling _ | Deleting _ -> false))

let no_address =
  test "what is no address is not tried" (fun w c ~settle ~failed ->
      W.add_repository w "pkg.getsente.io" ~on_added:(fun () ->
          Alcotest.fail "added");
      settle ();
      check_done "nothing" [] c;
      Alcotest.(check int) "told" 1 (List.length !failed))

let is_looking w =
  match W.repository_work w with
  | Looking -> true
  | Idle | Adding | Enabling _ | Disabling _ | Deleting _ -> false

let looking_holds_nothing_up name silent =
  test name
    ~with_:(fun c -> silent c Eio.Fiber.await_cancel)
    (fun w c ~settle ~failed:_ ->
      W.look_for_updates w;
      settle ();
      W.request w Uninstall [ "nano" ];
      settle ();
      check_done "changed" [ "save nano"; "uninstall nano" ] c;
      Alcotest.(check bool) "still looking" true (is_looking w))

let while_a_repository_is_silent =
  looking_holds_nothing_up "a silent repository holds up no change"
    (fun c silent -> c.refresh <- silent)

let while_a_store_is_silent =
  looking_holds_nothing_up "nor does a silent store" (fun c silent ->
      c.fetch_store <- silent)

let one_at_a_time =
  test "changes are made one at a time, in order"
    ~with_:(fun c -> c.offered <- [ F.package "zip" ])
    (fun w c ~settle ~failed:_ ->
      let fetched, finish = Eio.Promise.create () in
      c.fetches <- (fun _on_progress -> Eio.Promise.await fetched);
      W.request w Install [ "zip" ];
      settle ();
      W.request w Uninstall [ "nano" ];
      settle ();
      Alcotest.(check bool)
        "the second waits" true
        (match W.task w "nano" with
        | Some { stage = Waiting; _ } -> true
        | Some { stage = Preparing | Checking | Downloading _ | Applying; _ }
        | None ->
            false);
      Eio.Promise.resolve finish ();
      settle ();
      check_done "both" [ "install zip"; "save nano"; "uninstall nano" ] c;
      Alcotest.(check int) "none left" 0 (List.length (W.tasks w)))

let not_yet_added (c : F.computer) = c.added_ours <- false

let brings_ours =
  test "Sente's repository is added, once" ~with_:not_yet_added
    (fun w c ~settle ~failed:_ ->
      W.look_for_updates w;
      settle ();
      check_done "added" [ "add " ^ F.ours ] c;
      Alcotest.(check bool) "enabled" true (repository w "Sente").enabled;
      W.delete w (repository w "Sente");
      settle ();
      W.look_for_updates w;
      settle ();
      check_done "and stays deleted" [ "add " ^ F.ours; "remove Sente" ] c)

let leaves_ours_alone name with_ =
  test name
    ~with_:(fun c ->
      not_yet_added c;
      with_ c)
    (fun w c ~settle ~failed:_ ->
      W.look_for_updates w;
      settle ();
      check_done "nothing added" [] c;
      Alcotest.(check bool) "nor later" true c.added_ours)

let ours_is_there =
  leaves_ours_alone "Sente's repository, there already, is left" (fun c ->
      c.enabled <- [ far; ("Sente", F.ours) ])

let ours_is_disabled =
  leaves_ours_alone "Sente's repository, disabled, stays so" (fun c ->
      c.known <- Ok [ ("Sente", F.ours) ])

let ours_not_reached =
  test "Sente's repository, not reached, is added the next time"
    ~with_:(fun c ->
      not_yet_added c;
      c.add_fails <- Some "no network")
    (fun w c ~settle ~failed ->
      W.look_for_updates w;
      settle ();
      check_done "not added" [] c;
      Alcotest.(check int) "nobody is stopped" 0 (List.length !failed);
      c.add_fails <- None;
      W.look_for_updates w;
      settle ();
      check_done "added" [ "add " ^ F.ours ] c)

let () =
  Alcotest.run "packages"
    [
      ( "repositories",
        [ disabled_and_enabled; deleted; left_when_unreadable; no_address ] );
      ( "Sente's",
        [ brings_ours; ours_is_there; ours_is_disabled; ours_not_reached ] );
      ( "turns",
        [ one_at_a_time; while_a_repository_is_silent; while_a_store_is_silent ]
      );
    ]
