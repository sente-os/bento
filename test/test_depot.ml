module C = Catalogue
module P = Guitype_haiku.Package_kit

let ( / ) = Filename.concat

let gzip text =
  match Zipc_deflate.deflate text with
  | Error why -> Alcotest.fail why
  | Ok body ->
      let crc = Zipc_deflate.Crc_32.string text in
      let word n =
        String.init 4 (fun i ->
            Char.chr
              (Int32.to_int
                 (Int32.logand (Int32.shift_right_logical n (8 * i)) 0xffl)))
      in
      "\x1f\x8b\x08\x00\x00\x00\x00\x00\x00\xff" ^ body ^ word crc
      ^ word (Int32.of_int (String.length text))

let tar files =
  let entry (path, data) =
    let header = Bytes.make 512 '\000' in
    Bytes.blit_string path 0 header 0 (String.length path);
    let size = Printf.sprintf "%011o\000" (String.length data) in
    Bytes.blit_string size 0 header 124 12;
    Bytes.set header 156 '0';
    let padding =
      String.make ((512 - (String.length data mod 512)) mod 512) '\000'
    in
    Bytes.to_string header ^ data ^ padding
  in
  String.concat "" (List.map entry files) ^ String.make 1024 '\000'

let temporary () = Filename.temp_dir "depot" ""

let write path data =
  let rec make path =
    if not (Sys.file_exists path) then begin
      make (Filename.dirname path);
      Sys.mkdir path 0o755
    end
  in
  make (Filename.dirname path);
  Out_channel.with_open_bin path (fun out -> Out_channel.output_string out data)

(* The servers, as files under a folder each, and a fetch that copies from
   them: [at server path data] serves [data] at [path] of [server]. *)
let servers () =
  let root = temporary () in
  let folder server = root / Filename.basename server in
  let at server path data = write (folder server ^ path) data in
  let fetch ~url file =
    let found =
      List.find_map
        (fun server ->
          if String.starts_with ~prefix:server url then
            let path =
              String.sub url (String.length server)
                (String.length url - String.length server)
            in
            Some (folder server ^ path)
          else None)
        Depot.servers
    in
    match found with
    | Some path when Sys.file_exists path -> (
        let data = In_channel.with_open_bin path In_channel.input_all in
        (* As guitype-web's download, it makes no folder. *)
        match
          Out_channel.with_open_bin file (fun out ->
              Out_channel.output_string out data)
        with
        | () -> Ok ()
        | exception Sys_error why -> Error why)
    | _ -> Error (url ^ ": the server answered 404")
  in
  (at, fetch)

let haiku = "https://depot.haiku-os.org"
let sente = "https://pkg.getsente.io"

(* pkg.getsente.io alone. *)
let server () =
  let at, fetch = servers () in
  (at sente, fetch)

let repository identifier : P.repository =
  {
    name = "Sente";
    base_url = "https://pkg.getsente.io/airos/arm64";
    identifier;
    packages = [];
  }

let ours = "tag:getsente.io,2026:repositories/sente/airos/arm64"

let serve at =
  at "/__repository/all-en.json.gz"
    (gzip
       {|{"info":{},"items":[{"code":"sente","repositorySources":[
          {"code":"sente_arm64","identifier":"tag:getsente.io,2026:repositories/sente/airos/arm64","extraIdentifiers":[]},
          {"code":"sente_x86_64","identifier":"tag:getsente.io,2026:repositories/sente/haiku/x86_64"}]}]}|});
  at "/__pkg/all-sente_arm64-en.json.gz"
    (gzip
       {|{"info":{},"items":[
          {"name":"ditty","isDesktop":true,"pkgCategories":[{"code":"audio"}],
           "pkgVersions":[{"title":null},{"title":"Ditty","major":"1","minor":"0",
             "micro":"2","preRelease":"beta1","revision":3,"payloadLength":1500}],
           "pkgScreenshots":[{"code":"ditty-2","ordering":2},{"code":"ditty-1","ordering":1}]},
          {"name":"fontpack","pkgCategories":[{"code":"fonts"}],"pkgScreenshots":[]},
          {"name":"odd","pkgCategories":"none"}, 3]}|});
  at "/__pkgicon/all.tar.gz"
    (gzip (tar [ ("hicn/info.json", "{}"); ("hicn/ditty/icon.hvif", "ncif") ]))

let names = Alcotest.(list string)
let category_names cs = List.map C.category_name cs

let gzip_both_ways () =
  let text = String.concat "," (List.init 500 string_of_int) in
  Alcotest.(check (result string string))
    "what it holds" (Ok text)
    (Depot.gunzip (gzip text));
  Alcotest.(check bool) "no gzip" true (Result.is_error (Depot.gunzip "plain"))

let tar_files () =
  Alcotest.(check (list (pair string string)))
    "each file"
    [ ("a/b", "one"); ("c", String.make 700 'x') ]
    (Depot.untar (tar [ ("a/b", "one"); ("c", String.make 700 'x') ]))

let a_package_categories_and_pictures () =
  let at, fetch = server () in
  serve at;
  let folder = temporary () in
  let repositories = [ repository ours ] in
  Alcotest.(check int)
    "Haiku's server alone went wrong" 1
    (List.length (Depot.update ~fetch ~folder repositories));
  let t = Depot.read ~folder repositories in
  Alcotest.(check names)
    "its category" [ "Audio" ]
    (category_names (Depot.listing t "ditty").categories);
  Alcotest.(check names)
    "fonts are none of Bento's" []
    (category_names (Depot.listing t "fontpack").categories);
  Alcotest.(check names)
    "one not as it should be" []
    (category_names (Depot.listing t "odd").categories);
  Alcotest.(check names)
    "a package it lacks" []
    (category_names (Depot.listing t "nothing").categories);
  Alcotest.(check (pair (option string) bool))
    "its title, and a desktop program" (Some "Ditty", true)
    (let listing = Depot.listing t "ditty" in
     (listing.title, listing.desktop));
  Alcotest.(check bool)
    "one not said to be" false (Depot.listing t "fontpack").desktop;
  Alcotest.(check (option int))
    "the size of its file" (Some 1500)
    (Depot.size t ~version:"1.0.2~beta1-3" "ditty");
  Alcotest.(check (option int))
    "not of another version" None
    (Depot.size t ~version:"1.0.2-3" "ditty");
  let pictures = Depot.pictures t "ditty" in
  Alcotest.(check bool) "its icon" true (Option.is_some pictures.icon);
  Alcotest.(check names) "no screenshot yet" [] pictures.screenshots;
  let missing = Depot.missing t "ditty" in
  Alcotest.(check names)
    "the screenshots to fetch, in order"
    [
      "https://pkg.getsente.io/__pkgscreenshot/ditty-1.png";
      "https://pkg.getsente.io/__pkgscreenshot/ditty-2.png";
    ]
    (List.map fst missing);
  at "/__pkgscreenshot/ditty-2.png" "png";
  List.iter
    (fun (url, file) -> ignore (fetch ~url file : (unit, string) result))
    missing;
  Alcotest.(check int)
    "the one fetched" 1
    (List.length (Depot.pictures t "ditty").screenshots);
  Alcotest.(check (list bool))
    "in its place, after the one still to fetch" [ false; true ]
    (List.map Option.is_some (Depot.screenshots t "ditty"))

let each_repository_its_own () =
  let at, fetch = servers () in
  serve (at sente);
  let haikuports =
    "tag:haikuports.org,2013:repositories/haikuports/master/x86_64"
  in
  at haiku "/__repository/all-en.json.gz"
    (gzip
       (Printf.sprintf
          {|{"items":[{"code":"haikuports","repositorySources":[{"code":"haikuports_x86_64","identifier":"%s"}]}]}|}
          haikuports));
  at haiku "/__pkg/all-haikuports_x86_64-en.json.gz"
    (gzip
       {|{"items":[{"name":"ditty","pkgCategories":[{"code":"education"}],"pkgScreenshots":[]}]}|});
  at haiku "/__pkgicon/all.tar.gz" (gzip (tar []));
  let folder = temporary () in
  let repositories =
    [ { (repository haikuports) with name = "HaikuPorts" }; repository ours ]
  in
  Alcotest.(check names)
    "nothing went wrong" []
    (Depot.update ~fetch ~folder repositories);
  let t = Depot.read ~folder repositories in
  Alcotest.(check names)
    "ours" [ "Audio" ]
    (category_names (Depot.listing t ~repository:"Sente" "ditty").categories);
  Alcotest.(check names)
    "HaikuPorts'" [ "Education" ]
    (category_names
       (Depot.listing t ~repository:"HaikuPorts" "ditty").categories);
  Alcotest.(check bool)
    "ours, its icon" true
    (Option.is_some (Depot.pictures t ~repository:"Sente" "ditty").icon);
  Alcotest.(check bool)
    "HaikuPorts', none" false
    (Option.is_some (Depot.pictures t ~repository:"HaikuPorts" "ditty").icon);
  Alcotest.(check names)
    "of no repository, the first server's" [ "Education" ]
    (category_names (Depot.listing t "ditty").categories)

let another_repository_nothing () =
  let at, fetch = server () in
  serve at;
  let folder = temporary () in
  let repositories =
    [
      repository "tag:haikuports.org,2013:repositories/haikuports/master/arm64";
    ]
  in
  ignore (Depot.update ~fetch ~folder repositories : string list);
  let t = Depot.read ~folder repositories in
  Alcotest.(check names)
    "none of ours" []
    (category_names (Depot.listing t "ditty").categories);
  Alcotest.(check bool)
    "nor its packages fetched" false
    (Sys.file_exists (folder / "pkg.getsente.io" / "sente_arm64.json.gz"))

let a_failed_server_keeps_what_it_had () =
  let at, fetch = server () in
  serve at;
  let folder = temporary () in
  let repositories = [ repository ours ] in
  ignore (Depot.update ~fetch ~folder repositories : string list);
  let failing ~url:_ _ = Error "no network" in
  Alcotest.(check int)
    "each server went wrong" 2
    (List.length (Depot.update ~fetch:failing ~folder repositories));
  Alcotest.(check names)
    "what it had" [ "Audio" ]
    (category_names
       (Depot.listing (Depot.read ~folder repositories) "ditty").categories)

(* Nothing else yields once the icons are fetched, so a fiber gets to run
   before they are all there only if they are unpacked elsewhere. *)
let the_rest_goes_on () =
  let at, fetch = server () in
  serve at;
  let updating = ref true and went_on = ref false in
  Eio.Fiber.both
    (fun () ->
      ignore
        (Depot.update ~fetch ~folder:(temporary ()) [ repository ours ]
          : string list);
      updating := false)
    (fun () -> went_on := !updating);
  Alcotest.(check bool) "went on" true !went_on

let icons_not_written () =
  let at, fetch = server () in
  serve at;
  let folder = temporary () in
  write (folder / "pkg.getsente.io" / "icons") "a file, not a folder";
  Alcotest.(check int)
    "Haiku's server and ours" 2
    (List.length (Depot.update ~fetch ~folder [ repository ours ]))

let () =
  Eio_main.run @@ fun _env ->
  Alcotest.run "depot"
    [
      ( "files",
        [
          Alcotest.test_case "gzip" `Quick gzip_both_ways;
          Alcotest.test_case "tar" `Quick tar_files;
        ] );
      ( "a server",
        [
          Alcotest.test_case "a package's categories and pictures" `Quick
            a_package_categories_and_pictures;
          Alcotest.test_case "each repository its own" `Quick
            each_repository_its_own;
          Alcotest.test_case "another repository's, nothing" `Quick
            another_repository_nothing;
          Alcotest.test_case "a failed server keeps what it had" `Quick
            a_failed_server_keeps_what_it_had;
          Alcotest.test_case "the rest goes on beside its icons" `Quick
            the_rest_goes_on;
          Alcotest.test_case "icons that cannot be written are told of" `Quick
            icons_not_written;
        ] );
    ]
