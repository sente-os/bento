module C = Catalogue
module P = Guitype_haiku.Package_kit

let package ?(version = "1.0-1") ?(summary = "") ?(provides = []) name :
    P.package =
  {
    name;
    version;
    summary;
    description = "";
    urls = [];
    provides;
    copyrights = [];
    licenses = [];
  }

let none ?repository:_ _ = C.unlisted
let names entries = List.map (fun (e : C.entry) -> e.package.name) entries
let strings = Alcotest.(list string)

let one_entry_a_name_in_order () =
  let entries =
    C.make ~listing:none ~compare:String.compare
      ~repositories:
        [
          {
            name = "first";
            base_url = "";
            identifier = "";
            packages = [ package "zip"; package "awk" ];
          };
          {
            name = "second";
            base_url = "";
            identifier = "";
            packages = [ package "zip" ];
          };
        ]
      ~installed:[] ~saved:[]
  in
  Alcotest.check strings "sorted, once each" [ "awk"; "zip" ] (names entries);
  match List.rev entries with
  | zip :: _ ->
      Alcotest.(check string) "of one version" "1.0-1" zip.package.version;
      Alcotest.(check bool)
        "from the first" true
        (match zip.source with
        | Repository "first" -> true
        | Repository _ | Local | Saved -> false)
  | [] -> Alcotest.fail "no entries"

(* Package Kit compares versions, so what asks it is tried in the guest. *)
let only_on_haiku () =
  if not (Sys.file_exists "/boot/system") then Alcotest.skip ()

let installed_is_marked () =
  only_on_haiku ();
  let entries =
    C.make ~listing:none ~compare:P.compare_versions
      ~repositories:
        [
          {
            name = "r";
            base_url = "";
            identifier = "";
            packages = [ package "vim"; package "nano" ];
          };
        ]
      ~installed:[ package ~version:"8.2-1" "vim"; package "kernel" ]
      ~saved:[]
  in
  let status name =
    match
      List.find_opt
        (fun (e : C.entry) -> String.equal e.package.name name)
        entries
    with
    | Some { status = Installed { version }; _ } -> "installed " ^ version
    | Some { status = Updatable { installed }; _ } ->
        "updatable from " ^ installed
    | Some { status = Available; _ } -> "available"
    | None -> "missing"
  in
  Alcotest.(check (list string))
    "each as it is"
    [ "installed 8.2-1"; "available"; "installed 1.0-1" ]
    [ status "vim"; status "nano"; status "kernel" ];
  Alcotest.(check bool)
    "the one no repository offers is local" true
    (List.exists
       (fun (e : C.entry) ->
         String.equal e.package.name "kernel"
         && match e.source with Local -> true | Repository _ | Saved -> false)
       entries)

let catalogue =
  C.make ~listing:none ~compare:P.compare_versions
    ~repositories:
      [
        {
          name = "r";
          base_url = "";
          identifier = "";
          packages =
            [
              package ~summary:"A text editor" "nano";
              package ~summary:"Edit text, the vi way" "vim";
              package ~summary:"Archives in the zip format" "unzip";
              package ~summary:"Zip archives" "zip";
            ];
        };
      ]
    ~installed:[] ~saved:[]

let empty_query_finds_all () =
  Alcotest.check strings "everything"
    [ "nano"; "unzip"; "vim"; "zip" ]
    (names (C.search "  " catalogue))

let ranks_name_first () =
  Alcotest.check strings "start of name, in name, in summary" [ "zip"; "unzip" ]
    (names (C.search "ZIP" catalogue))

let every_word_counts () =
  Alcotest.check strings "both words, name or summary" [ "nano"; "vim" ]
    (names (C.search "text edit" catalogue));
  Alcotest.check strings "nothing has both" []
    (names (C.search "zip editor" catalogue))

let finds_the_maker () =
  let made =
    {
      (package ~summary:"A small calendar" "cally") with
      copyrights = [ "2026 Sente" ];
    }
  in
  let entries =
    C.make ~listing:none ~compare:P.compare_versions
      ~repositories:
        [
          {
            name = "far";
            base_url = "";
            identifier = "";
            packages = [ made; package ~summary:"Zip archives" "zip" ];
          };
        ]
      ~installed:[] ~saved:[]
  in
  Alcotest.check strings "by who made it" [ "cally" ]
    (names (C.search "sente" entries));
  Alcotest.check strings "not by its repository" []
    (names (C.search "far" entries))

let missing_names_the_need () =
  let check expected message =
    Alcotest.(check (option string)) message expected (C.missing message)
  in
  check (Some "libffi")
    "nothing provides lib:libffi needed by python3.10-3.10.19_bootstrap-1";
  check (Some "libffi")
    "nothing provides lib:libffi>=3 needed by python3.10-3.10.19-1";
  check (Some "perl") "nothing provides cmd:perl needed by texinfo-7.1-1";
  check None "Failed to find a match for \"x\": Name not found"

let kinds_from_what_is_provided () =
  let kind =
    Alcotest.testable
      (fun f (k : C.kind) ->
        Format.pp_print_string f
          (match k with App -> "App" | Tool -> "Tool" | Other -> "Other"))
      (fun (a : C.kind) b ->
        match (a, b) with
        | App, App | Tool, Tool | Other, Other -> true
        | (App | Tool | Other), _ -> false)
  in
  let check name provides expected =
    Alcotest.check kind name expected
      (C.kind_of ~desktop:false (package ~provides name))
  in
  check "bento" [ "bento"; "app:Bento" ] App;
  check "git" [ "git"; "cmd:git"; "cmd:git_shell" ] Tool;
  check "ncurses6" [ "ncurses6"; "cmd:tic"; "lib:libncursesw" ] Tool;
  check "zstd" [ "zstd"; "lib:libzstd" ] Other;
  check "noto" [ "noto" ] Other;
  check "ncurses6_devel" [ "ncurses6_devel"; "cmd:ncursesw6_config" ] Other;
  check "haiku" [ "haiku"; "cmd:df" ] Other;
  check "airos_curl" [ "airos_curl"; "cmd:curl" ] Other;
  check "haikuporter" [ "haikuporter"; "cmd:haikuporter" ] Tool

let a_newer_offer_is_an_update () =
  only_on_haiku ();
  let entries =
    C.make ~listing:none ~compare:P.compare_versions
      ~repositories:
        [
          {
            name = "r";
            base_url = "";
            identifier = "";
            packages =
              [ package ~version:"1.2-10" "tar"; package ~version:"1.2-9" "xz" ];
          };
        ]
      ~installed:
        [ package ~version:"1.2-9" "tar"; package ~version:"1.2-9" "xz" ]
      ~saved:[]
  in
  let updatable =
    List.filter_map
      (fun (e : C.entry) ->
        match e.status with
        | Updatable { installed } ->
            Some (e.package.name ^ " " ^ installed ^ " to " ^ e.package.version)
        | Installed _ | Available -> None)
      entries
  in
  Alcotest.check strings "by Package Kit's order, not the string's"
    [ "tar 1.2-9 to 1.2-10" ] updatable

let app_names_have_spaces () =
  let name provides = C.app_name (package ~provides "x") in
  Alcotest.(check (option string))
    "spaces" (Some "caesar iii")
    (name [ "julius"; "app:caesar_iii" ]);
  Alcotest.(check (option string)) "none" None (name [ "git"; "cmd:git" ])

let a_game_a_store_lists () =
  let entries =
    C.make
      ~listing:(fun ?repository:_ name ->
        match name with
        | "julius" | "julius_devel" ->
            {
              title = Some "Caesar III";
              desktop = true;
              categories = [ C.Games ];
            }
        | _ -> C.unlisted)
      ~compare:String.compare
      ~repositories:
        [
          {
            name = "far";
            base_url = "";
            identifier = "";
            packages =
              [ package "julius"; package "julius_devel"; package "fceumm" ];
          };
        ]
      ~installed:[] ~saved:[]
  in
  let apps =
    List.filter_map
      (fun (e : C.entry) ->
        match e.kind with App -> Some (C.title e) | Tool | Other -> None)
      entries
  in
  Alcotest.check strings "an app, by its title there" [ "Caesar III" ] apps;
  Alcotest.(check bool)
    "found by it" true
    (List.exists
       (fun (e : C.entry) -> String.equal e.package.name "julius")
       (C.search "caesar" entries))

let category_name = function Some c -> C.category_name c | None -> "none"

let filed_under_its_first () =
  let entries =
    C.make
      ~listing:(fun ?repository:_ name ->
        {
          C.unlisted with
          categories =
            (match name with
            | "vlc" -> [ C.Audio; C.Video ]
            | "git" -> [ C.Development ]
            | _ -> []);
        })
      ~compare:P.compare_versions
      ~repositories:
        [
          {
            name = "far";
            base_url = "";
            identifier = "";
            packages = [ package "vlc"; package "git"; package "zlib" ];
          };
        ]
      ~installed:[] ~saved:[]
  in
  let filed name =
    category_name
      (Option.bind
         (List.find_opt
            (fun (e : C.entry) -> String.equal e.package.name name)
            entries)
         C.category)
  in
  Alcotest.(check string) "several" "Audio" (filed "vlc");
  Alcotest.(check string) "one" "Development" (filed "git")

let none_given_none () =
  let entries =
    C.make ~listing:none ~compare:P.compare_versions
      ~repositories:
        [
          {
            name = "far";
            base_url = "";
            identifier = "";
            packages = [ package "zlib" ];
          };
        ]
      ~installed:[ package "julius" ]
      ~saved:[]
  in
  List.iter
    (fun e ->
      Alcotest.(check string)
        e.C.package.name "none"
        (category_name (C.category e)))
    entries

let each_category_has_a_name () =
  Alcotest.(check int) "HaikuDepot's eleven" 11 (List.length C.categories);
  List.iter
    (fun c ->
      Alcotest.(check bool) "named" true (String.length (C.category_name c) > 0))
    C.categories

let write path = Out_channel.with_open_bin path (fun _ -> ())

let pictures_of_a_package () =
  let folder = Filename.temp_dir "pictures" "" in
  let make parts =
    let path = List.fold_left Filename.concat folder parts in
    Sys.mkdir path 0o755;
    path
  in
  let found name =
    let p = C.pictures ~folder name in
    List.map Filename.basename
      (Option.to_list p.icon
      @ Option.to_list p.background
      @ Option.to_list p.logo @ p.screenshots)
  in
  Alcotest.check strings "a repository without any" [] (found "weather");
  let _ : string = make [ "pictures" ] and _ : string = make [ "games" ] in
  let weather = make [ "pictures"; "weather" ]
  and julius = make [ "games"; "julius" ] in
  Alcotest.check strings "a package with none of its own" [] (found "weather");
  List.iter
    (fun name -> write (Filename.concat weather name))
    [
      "icon.hvif";
      "background.jpg";
      "screenshot-1.png";
      "screenshot-2.jpg";
      "screenshot-4.png";
    ];
  for n = 1 to 10 do
    write (Filename.concat julius (Printf.sprintf "screenshot-%d.jpg" n))
  done;
  write (Filename.concat julius "logo.png");
  Alcotest.check strings "up to a screenshot missing"
    [ "icon.hvif"; "background.jpg"; "screenshot-1.png"; "screenshot-2.jpg" ]
    (found "weather");
  Alcotest.check strings "a game's, the tenth last"
    ("logo.png"
    :: List.init 10 (fun n -> Printf.sprintf "screenshot-%d.jpg" (n + 1)))
    (found "julius")

let heading_a_page () =
  let check what expected pictures =
    Alcotest.(check (option string)) what expected (C.banner pictures)
  in
  let screenshots = [ "1.png"; "2.png" ] in
  check "nothing" None C.no_pictures;
  check "its first screenshot" (Some "1.png") { C.no_pictures with screenshots };
  check "its background before them" (Some "back.jpg")
    { C.no_pictures with background = Some "back.jpg"; screenshots }

let listed ~enabled ~known =
  List.map
    (fun (r : C.repository) -> Printf.sprintf "%s %s %b" r.name r.url r.enabled)
    (C.repositories ~enabled ~known)

let repositories_enabled_and_known () =
  Alcotest.check strings "none" [] (listed ~enabled:[] ~known:[]);
  Alcotest.check strings
    "each URL once, by name, enabled where the system has it"
    [ "Extra e false"; "Haiku h true"; "Sente y true" ]
    (listed
       ~enabled:[ ("Sente", "y"); ("Haiku", "h") ]
       ~known:[ ("Sente", "y"); ("Extra", "e"); ("Extra", "e") ])

let repository name packages : P.repository =
  { name; base_url = ""; identifier = ""; packages }

let the_newest_of_several () =
  let zip ~version = [ package ~version "zip" ] in
  let check label expected repositories =
    match
      C.make ~listing:none ~compare:String.compare ~repositories
        ~installed:(zip ~version:"1") ~saved:[]
    with
    | [ { package; source = Repository name; status; _ } ] ->
        Alcotest.(check string)
          label expected
          (Printf.sprintf "%s %s %s" name package.version
             (match status with
             | Updatable _ -> "updatable"
             | Installed _ -> "installed"
             | Available -> "available"))
    | _ -> Alcotest.fail "not one entry of a repository"
  in
  let old = repository "a" (zip ~version:"1")
  and newer = repository "b" (zip ~version:"2") in
  check "the newest, read last" "b 2 updatable" [ old; newer ];
  check "the newest, read first" "b 2 updatable" [ newer; old ]

let copies_kept () =
  let entries =
    C.make ~listing:none ~compare:String.compare
      ~repositories:
        [
          repository "here"
            [
              package "zip";
              package ~version:"2" "nano";
              package ~version:"0" "xz";
            ];
          repository "far" [ package "git"; package ~version:"2" "vim" ];
        ]
      ~installed:
        (List.map package [ "python"; "zip"; "nano"; "xz"; "git"; "vim" ])
      ~saved:[]
  in
  let is_local = String.equal "here" in
  Alcotest.check strings
    "all a local repository has no such version of, nor a newer"
    [ "python"; "xz"; "git"; "vim"; "unknown" ]
    (C.to_save ~is_local entries
       [ "python"; "zip"; "nano"; "xz"; "git"; "vim"; "unknown" ]);
  Alcotest.check strings "none of none" [] (C.to_save ~is_local entries [])

let saved_can_return () =
  let entries =
    C.make ~listing:none ~compare:String.compare
      ~repositories:[ repository "r" [ package "zip" ] ]
      ~installed:[ package "python" ]
      ~saved:
        (package ~version:"2-1" "wifi"
        :: package ~version:"3-1" "wifi"
        :: package ~version:"1-1" "wifi"
        :: List.map package [ "python"; "zip" ])
  in
  let shown (e : C.entry) =
    e.package.name ^ " "
    ^ (match e.source with
      | Repository r -> r
      | Local -> "local"
      | Saved -> "saved")
    ^ if C.is_installed e then " installed" else ""
  in
  Alcotest.check strings "offered when neither installed nor a repository's"
    [ "python local installed"; "wifi saved"; "zip r" ]
    (List.map shown entries);
  Alcotest.check strings "in the newest version" [ "3-1" ]
    (List.filter_map
       (fun (e : C.entry) ->
         if String.equal e.package.name "wifi" then Some e.package.version
         else None)
       entries)

let makers_from_copyrights () =
  let makers copyrights = C.makers { (package "weather") with copyrights } in
  Alcotest.check strings "none" [] (makers []);
  Alcotest.check strings "its holder, without the years"
    [ "HaikuArchives Team" ]
    (makers [ "2014-2026 HaikuArchives Team" ]);
  Alcotest.check strings "several in one"
    [ "Charles MacDonald, Eke-Eke" ]
    (makers [ "1998-2003 Charles MacDonald, 2007-2026 Eke-Eke" ]);
  Alcotest.check strings "a notice in full" [ "Haiku, Inc." ]
    (makers [ "Copyright \u{00A9} 2001, 2005 Haiku, Inc." ]);
  Alcotest.check strings "years alone name nobody" [ "A"; "B" ]
    (makers [ "2001 A"; "2026"; "B" ])

let () =
  Alcotest.run "catalogue"
    [
      ( "make",
        [
          Alcotest.test_case "one entry a name, in order" `Quick
            one_entry_a_name_in_order;
          Alcotest.test_case "the newest of several" `Quick
            the_newest_of_several;
          Alcotest.test_case "installed is marked" `Quick installed_is_marked;
          Alcotest.test_case "a newer offer is an update" `Quick
            a_newer_offer_is_an_update;
        ] );
      ( "search",
        [
          Alcotest.test_case "an empty query finds all" `Quick
            empty_query_finds_all;
          Alcotest.test_case "names rank first" `Quick ranks_name_first;
          Alcotest.test_case "every word counts" `Quick every_word_counts;
          Alcotest.test_case "finds the maker" `Quick finds_the_maker;
        ] );
      ( "kind",
        [
          Alcotest.test_case "from what is provided" `Quick
            kinds_from_what_is_provided;
          Alcotest.test_case "app names have spaces" `Quick
            app_names_have_spaces;
          Alcotest.test_case "a game a store lists" `Quick a_game_a_store_lists;
        ] );
      ( "makers",
        [ Alcotest.test_case "from copyrights" `Quick makers_from_copyrights ]
      );
      ( "uninstall",
        [
          Alcotest.test_case "keeps a copy" `Quick copies_kept;
          Alcotest.test_case "can be undone" `Quick saved_can_return;
        ] );
      ( "pictures",
        [
          Alcotest.test_case "those a package has" `Quick pictures_of_a_package;
          Alcotest.test_case "what heads its page" `Quick heading_a_page;
        ] );
      ( "repositories",
        [
          Alcotest.test_case "enabled and known" `Quick
            repositories_enabled_and_known;
        ] );
      ( "missing",
        [
          Alcotest.test_case "names what is needed" `Quick
            missing_names_the_need;
        ] );
      ( "category",
        [
          Alcotest.test_case "filed under its first" `Quick
            filed_under_its_first;
          Alcotest.test_case "none given, none" `Quick none_given_none;
          Alcotest.test_case "each has a name" `Quick each_category_has_a_name;
        ] );
    ]
