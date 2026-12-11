let write path text =
  Out_channel.with_open_bin path (fun c -> output_string c text)

let packages record =
  let folder = Filename.temp_dir "stock" "" in
  let release = Filename.concat folder "release" in
  write release {|{"format":1,"id":"r1"}|};
  Option.iter (write (Filename.concat folder "r1.json")) record;
  Stock.packages ~release ~records:folder

let check label expected record =
  Alcotest.(check (option (list string))) label expected (packages record)

let recorded () =
  check "named"
    (Some [ "a"; "b" ])
    (Some {|{"packages":[{"name":"a","file":"a-1.hpkg"},{"name":"b"}]}|})

let unknown () =
  check "no record" None None;
  check "not JSON" None (Some "{");
  check "no packages" None (Some "{}");
  Alcotest.(check (option (list string)))
    "not air/OS" None
    (Stock.packages ~release:"/nowhere" ~records:"/nowhere")

let () =
  Alcotest.run "stock"
    [
      ( "packages",
        [
          Alcotest.test_case "as recorded" `Quick recorded;
          Alcotest.test_case "unknown" `Quick unknown;
        ] );
    ]
