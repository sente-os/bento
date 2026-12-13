module P = Package_kit

type source = Repository of string | Local | Saved

type status =
  | Available
  | Installed of { version : string }
  | Updatable of { installed : string }

type kind = App | Tool | Other

let kind_of (p : P.package) =
  let provides prefix = List.exists (String.starts_with ~prefix) p.provides in
  let system =
    String.equal p.name "haiku"
    || String.starts_with ~prefix:"haiku_" p.name
    || String.starts_with ~prefix:"airos_" p.name
  in
  let development =
    List.exists
      (fun suffix -> String.ends_with ~suffix p.name)
      [ "_devel"; "_debuginfo"; "_source" ]
  in
  if system || development then Other
  else if provides "app:" then App
  else if provides "cmd:" then Tool
  else Other

type entry = {
  package : P.package;
  source : source;
  status : status;
  kind : kind;
}

type category =
  | Audio
  | Business
  | Development
  | Education
  | Games
  | Graphics
  | Internet
  | Productivity
  | Science
  | System
  | Video

let categories =
  [
    Audio;
    Business;
    Development;
    Education;
    Games;
    Graphics;
    Internet;
    Productivity;
    Science;
    System;
    Video;
  ]

let category_name = function
  | Audio -> "Audio"
  | Business -> "Business"
  | Development -> "Development"
  | Education -> "Education"
  | Games -> "Games"
  | Graphics -> "Graphics"
  | Internet -> "Internet & network"
  | Productivity -> "Productivity"
  | Science -> "Science & mathematics"
  | System -> "System & utilities"
  | Video -> "Video"

(* Until depot data names each package's categories, as Haiku's depot
   server does, the apps and tools our two repositories offer. *)
let category_table =
  [
    ("ditty", Audio);
    ("amp", Audio);
    ("cally", Productivity);
    ("aircal", Productivity);
    ("markdown", Productivity);
    ("telly", Video);
    ("airtime", Video);
    ("airshot", Graphics);
    ("spotty", System);
    ("airtop", System);
    ("airimager", System);
    ("clipper", System);
    ("dockbert", System);
    ("secrets", System);
    ("linuxvm", System);
    ("timesync", System);
    ("summit", Internet);
    ("rclone", Internet);
    ("corsixth", Games);
    ("ioquake3", Games);
    ("openttd", Games);
    ("cmake", Development);
    ("nodejs22", Development);
    ("postgresql18", Development);
    ("docker_cli", Development);
    ("games", Games);
    ("julius", Games);
    ("half_life", Games);
    ("xash3d", Games);
    ("binutils", Development);
    ("gcc", Development);
    ("make", Development);
    ("m4", Development);
    ("ocaml", Development);
    ("dune", Development);
    ("opam", Development);
    ("git", Development);
    ("pkgconf", Development);
    ("patch", Development);
    ("diffutils", Development);
    ("python3.12", Development);
    ("bash", System);
    ("coreutils", System);
    ("findutils", System);
    ("grep", System);
    ("sed", System);
    ("gawk", System);
    ("tar", System);
    ("gzip", System);
    ("bzip2", System);
    ("xz", System);
    ("zstd", System);
    ("less", System);
    ("nano", System);
    ("bento", System);
    ("userland_fs", System);
    ("openssh", Internet);
    ("smbfs", Internet);
    ("wpa_supplicant", Internet);
    ("airos_curl", Internet);
    ("weather", Internet);
    ("airos_lame", Audio);
    ("rock5_ffmpeg", Video);
    ("dav1d", Video);
  ]

let category_of name = List.assoc_opt name category_table

let app_name (p : Package_kit.package) =
  List.find_map
    (fun provide ->
      match String.split_on_char ':' provide with
      | [ "app"; name ] when not (String.equal name "") ->
          Some (String.map (function '_' -> ' ' | c -> c) name)
      | _ -> None)
    p.provides

let is_years word =
  String.exists (function '0' .. '9' -> true | _ -> false) word
  && String.for_all
       (function '0' .. '9' | '-' | ',' -> true | _ -> false)
       word

let is_notice word =
  List.mem (String.lowercase_ascii word) [ ""; "copyright"; "(c)"; "\u{00A9}" ]

let makers (p : Package_kit.package) =
  List.filter_map
    (fun copyright ->
      let words = String.split_on_char ' ' copyright in
      match List.filter (fun w -> not (is_years w || is_notice w)) words with
      | [] -> None
      | words -> Some (String.concat " " words))
    p.copyrights

let title e =
  String.capitalize_ascii
    (Option.value (app_name e.package) ~default:e.package.name)

let own = "bento"

let to_save ~is_local entries names =
  let obtainable e =
    match (e.source, e.status) with
    | Repository name, Installed { version } ->
        is_local name && String.equal version e.package.version
    | Repository name, Updatable _ -> is_local name
    | Repository _, Available | (Local | Saved), _ -> false
  in
  List.filter
    (fun name ->
      not
        (List.exists
           (fun e -> String.equal e.package.name name && obtainable e)
           entries))
    names

let is_installed e =
  match e.status with Installed _ | Updatable _ -> true | Available -> false

let make ~compare ~repositories ~installed ~saved =
  let versions = Hashtbl.create 256 in
  List.iter
    (fun (p : P.package) -> Hashtbl.replace versions p.name p.version)
    installed;
  let status_of (p : P.package) =
    match Hashtbl.find_opt versions p.name with
    | Some version when compare p.version version > 0 ->
        Updatable { installed = version }
    | Some version -> Installed { version }
    | None -> Available
  in
  let entries = Hashtbl.create 1024 in
  List.iter
    (fun (r : P.repository) ->
      List.iter
        (fun (p : P.package) ->
          if not (Hashtbl.mem entries p.name) then
            Hashtbl.add entries p.name
              {
                package = p;
                source = Repository r.name;
                status = status_of p;
                kind = kind_of p;
              })
        r.packages)
    repositories;
  List.iter
    (fun (p : P.package) ->
      if not (Hashtbl.mem entries p.name) then
        Hashtbl.add entries p.name
          {
            package = p;
            source = Local;
            status = Installed { version = p.version };
            kind = kind_of p;
          })
    installed;
  List.iter
    (fun (p : P.package) ->
      let offer () =
        Hashtbl.replace entries p.name
          { package = p; source = Saved; status = Available; kind = kind_of p }
      in
      match Hashtbl.find_opt entries p.name with
      | None -> offer ()
      | Some { source = Saved; package; _ } ->
          if compare p.version package.version > 0 then offer ()
      | Some { source = Repository _ | Local; _ } -> ())
    saved;
  Hashtbl.to_seq_values entries
  |> List.of_seq
  |> List.sort (fun a b -> String.compare a.package.name b.package.name)

(* Search runs at each keystroke over every entry, so it allocates nothing
   per position. *)
let contains ~sub s =
  let n = String.length sub and m = String.length s in
  let rec matches i j =
    j = n || (Char.equal s.[i + j] sub.[j] && matches i (j + 1))
  in
  let rec at i = i + n <= m && (matches i 0 || at (i + 1)) in
  at 0

let matches query text =
  let text = String.lowercase_ascii text in
  String.lowercase_ascii query
  |> String.split_on_char ' '
  |> List.for_all (fun word -> String.equal word "" || contains ~sub:word text)

let words query =
  String.split_on_char ' ' (String.lowercase_ascii (String.trim query))
  |> List.filter (fun w -> not (String.equal w ""))

(* What a search looks in. *)
let searched e =
  String.lowercase_ascii
    (String.concat " "
       ((e.package.name :: Option.to_list (app_name e.package))
       @ (e.package.summary :: makers e.package)))

let finds query e =
  let text = searched e in
  List.for_all (fun word -> contains ~sub:word text) (words query)

let search query entries =
  let query = String.lowercase_ascii (String.trim query) in
  match words query with
  | [] -> entries
  | words ->
      let found =
        List.filter_map
          (fun e ->
            let name = String.lowercase_ascii e.package.name in
            let text = searched e in
            if List.for_all (fun word -> contains ~sub:word text) words then
              let rank =
                if String.starts_with ~prefix:query name then 0
                else if contains ~sub:query name then 1
                else 2
              in
              Some (rank, e)
            else None)
          entries
      in
      List.stable_sort (fun (a, _) (b, _) -> Int.compare a b) found
      |> List.map snd

(* What the solver says a package needs and no repository offers, from
   "nothing provides lib:libffi>=3 needed by python3.10-3.10.19-1": the name
   alone, as a person would say it. *)
let missing message =
  let prefix = "nothing provides " in
  if not (String.starts_with ~prefix message) then None
  else
    let rest =
      String.sub message (String.length prefix)
        (String.length message - String.length prefix)
    in
    let word =
      match String.index_opt rest ' ' with
      | Some i -> String.sub rest 0 i
      | None -> rest
    in
    let word =
      match String.index_opt word ':' with
      | Some i -> String.sub word (i + 1) (String.length word - i - 1)
      | None -> word
    in
    let stop = ref (String.length word) in
    String.iteri
      (fun i c -> if i < !stop && String.contains "<>=" c then stop := i)
      word;
    Some (String.sub word 0 !stop)

type pictures = {
  icon : string option;
  background : string option;
  logo : string option;
  screenshots : string list;
}

let no_pictures =
  { icon = None; background = None; logo = None; screenshots = [] }

let pictures ~folder name =
  let in_ part = Filename.concat (Filename.concat folder part) name in
  match List.find_opt Sys.file_exists [ in_ "pictures"; in_ "games" ] with
  | None -> no_pictures
  | Some place ->
      let file names =
        List.find_opt Sys.file_exists (List.map (Filename.concat place) names)
      in
      let[@tail_mod_cons] rec screenshots n =
        match
          file
            [
              Printf.sprintf "screenshot-%d.png" n;
              Printf.sprintf "screenshot-%d.jpg" n;
            ]
        with
        | Some shot -> shot :: screenshots (n + 1)
        | None -> []
      in
      {
        icon = file [ "icon.hvif" ];
        background = file [ "background.jpg" ];
        logo = file [ "logo.png" ];
        screenshots = screenshots 1;
      }

let banner pictures =
  match (pictures.background, pictures.screenshots) with
  | (Some _ as background), _ -> background
  | None, screenshot :: _ -> Some screenshot
  | None, [] -> None

type repository = { name : string; url : string; enabled : bool }

let repositories ~enabled ~known =
  let add ~enabled found (name, url) =
    if List.exists (fun r -> String.equal r.url url) found then found
    else { name; url; enabled } :: found
  in
  let found = List.fold_left (add ~enabled:true) [] enabled in
  List.fold_left (add ~enabled:false) found known
  |> List.sort (fun a b -> String.compare a.name b.name)
