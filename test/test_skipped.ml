module S = Work.Skipped

let entry version : Catalogue.entry =
  {
    package = Fake_computer.package ~version "wifi";
    source = Local;
    status = Updatable { installed = "1-1" };
    kind = Tool;
    listed_as = None;
    categories = [];
  }

let text = Alcotest.(check string)

let kept () =
  text "both ways" "wifi=1-2,nano=2~beta-1"
    (S.to_text (S.of_text "wifi=1-2,nano=2~beta-1"));
  text "none" "" (S.to_text (S.of_text ""));
  text "what is no pair" "nano=2-1"
    (S.to_text (S.of_text "wifi,nano=2-1,a=b=c"))

let ticked_again () =
  let old = entry "1-2" and newer = entry "1-3" in
  let skipped = S.set (S.of_text "gone=1-1") ~offered:[ old ] old true in
  text "only what is offered" "wifi=1-2" (S.to_text skipped);
  let is_skipped (e : Catalogue.entry) =
    S.mem skipped ~name:e.package.name ~version:e.package.version
  in
  Alcotest.(check (pair bool bool))
    "it, and not a newer one" (true, false)
    (is_skipped old, is_skipped newer);
  text "taken back" "" (S.to_text (S.set skipped ~offered:[ old ] old false))

let () =
  Alcotest.run "skipped updates"
    [
      ( "skipped",
        [
          Alcotest.test_case "kept as text" `Quick kept;
          Alcotest.test_case "a newer one is ticked again" `Quick ticked_again;
        ] );
    ]
