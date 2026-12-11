let write path text =
  Out_channel.with_open_bin path (fun c -> Out_channel.output_string c text)

let read path = In_channel.with_open_bin path In_channel.input_all

let within f () =
  let root = Filename.temp_dir "saved" "" in
  let installed = Filename.concat root "packages" in
  Sys.mkdir installed 0o755;
  f ~installed ~folder:(List.fold_left Filename.concat root [ "data"; "Saved" ])

let names folder = List.map Filename.basename (Saved.files ~folder)
let strings = Alcotest.(list string)
let result = Alcotest.(result unit string)

let save ~folder ~installed names =
  Result.map_error Saved.error_to_string (Saved.save ~folder ~installed names)

let copies ~installed ~folder =
  Alcotest.check strings "none yet" [] (names folder);
  let big = String.init 200_000 (fun i -> Char.chr (i mod 251)) in
  write (Filename.concat installed "wifi-1.0-1-arm64.hpkg") big;
  write (Filename.concat installed "wifi_firmware-2-1-any.hpkg") "other";
  Alcotest.check result "saved" (Ok ()) (save ~folder ~installed [ "wifi" ]);
  Alcotest.check strings "that one alone"
    [ "wifi-1.0-1-arm64.hpkg" ]
    (names folder);
  Alcotest.(check bool)
    "whole" true
    (String.equal big (read (Filename.concat folder "wifi-1.0-1-arm64.hpkg")));
  Alcotest.check result "saved again" (Ok ())
    (save ~folder ~installed [ "wifi"; "wifi_firmware" ]);
  Alcotest.check strings "both"
    [ "wifi-1.0-1-arm64.hpkg"; "wifi_firmware-2-1-any.hpkg" ]
    (names folder)

let one_version ~installed ~folder =
  write (Filename.concat installed "a-1-1-arm64.hpkg") "old";
  Alcotest.check result "the old" (Ok ()) (save ~folder ~installed [ "a" ]);
  Sys.remove (Filename.concat installed "a-1-1-arm64.hpkg");
  write (Filename.concat installed "a-2-1-arm64.hpkg") "new";
  Alcotest.check result "the new" (Ok ()) (save ~folder ~installed [ "a" ]);
  Alcotest.check strings "in its place" [ "a-2-1-arm64.hpkg" ] (names folder)

let damaged ~installed ~folder =
  write (Filename.concat installed "a-1-1-arm64.hpkg") "whole";
  Alcotest.check result "saved" (Ok ()) (save ~folder ~installed [ "a" ]);
  write (Filename.concat folder "a-1-1-arm64.hpkg") "broken";
  Alcotest.check result "saved over a damaged one" (Ok ())
    (save ~folder ~installed [ "a" ]);
  Alcotest.(check string)
    "whole again" "whole"
    (read (Filename.concat folder "a-1-1-arm64.hpkg"))

let refuses ~installed ~folder =
  write (Filename.concat installed "a-1-1-arm64.hpkg") "a";
  Alcotest.check result "one without a file"
    (Error "the file of b was not found")
    (save ~folder ~installed [ "a"; "b" ]);
  write (Filename.concat installed "a-2-1-arm64.hpkg") "a";
  Alcotest.check result "one with two" (Error "a has more than one file")
    (save ~folder ~installed [ "a" ])

let nowhere ~installed ~folder =
  write (Filename.concat installed "a-1-1-arm64.hpkg") "a";
  let root = Filename.dirname (Filename.dirname folder) in
  write (Filename.concat root "data") "a file where the folder goes";
  Alcotest.(check bool)
    "an error, not an exception" true
    (Result.is_error (save ~folder ~installed [ "a" ]))

(* A copy cut short is under another name, and no copy. *)
let cut_short ~installed ~folder =
  write (Filename.concat installed "a-1-1-arm64.hpkg") "a";
  Alcotest.check result "saved" (Ok ()) (save ~folder ~installed [ "a" ]);
  write (Filename.concat folder "b-1-1-arm64.hpkg.part") "b";
  Alcotest.check strings "not listed" [ "a-1-1-arm64.hpkg" ] (names folder)

let () =
  let case name f = Alcotest.test_case name `Quick (within f) in
  Alcotest.run "saved"
    [
      ( "copies",
        [
          case "are whole" copies;
          case "are of one version" one_version;
          case "are mended" damaged;
          case "or it says why not" refuses;
          case "with nowhere to go" nowhere;
          case "cut short do not count" cut_short;
        ] );
    ]
