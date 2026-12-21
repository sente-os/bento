module K = Work.Known_repositories

let known = Alcotest.(result (list (pair string string)) reject)

let none_yet () =
  let file = Filename.concat (Filename.temp_dir "known" "") "settings" in
  Alcotest.check known "none" (Ok []) (K.read file)

let damaged () =
  let file = Filename.temp_file "known" "" in
  let held = "no message of Haiku's" in
  Out_channel.with_open_bin file (fun out -> Out_channel.output_string out held);
  Alcotest.(check bool) "not read" true (Result.is_error (K.read file));
  Alcotest.(check bool)
    "not written" true
    (Result.is_error (K.write file [ ("a", "https://a.org") ]));
  Alcotest.(check string)
    "left as it was" held
    (In_channel.with_open_bin file In_channel.input_all)

let () =
  Alcotest.run "known repositories"
    [
      ( "the file",
        [
          Alcotest.test_case "none before there is one" `Quick none_yet;
          Alcotest.test_case "a damaged one is left" `Quick damaged;
        ] );
    ]
