type install = { package : string; repository : string }

type t = {
  id : string;
  revision : int;
  name : string;
  author : string;
  description : string;
  icon : string option;
  preview : string option;
  uninstall : string list;
  install : install list;
  unsupported : string list;
}

type error =
  [ `Remix of [ `Unreadable | `Too_large | `Newer | `Invalid of string ] ]

let error_to_string (`Remix why) =
  match why with
  | `Unreadable -> "The file is not a remix, or is damaged."
  | `Too_large -> "The remix is too large."
  | `Newer -> "The remix needs a newer Bento."
  | `Invalid part -> Printf.sprintf "The remix's %s is not valid." part

let ( let* ) = Result.bind
let format = 1
let max_size = 10 * 1024 * 1024
let max_recipe = 64 * 1024
let max_items = 1000
let recipe_file = "remix.json"
let icon_file = "icon.png"
let preview_file = "preview.jpg"
let invalid part = Error (`Remix (`Invalid part))
let check part ok = if ok then Ok () else invalid part

let rec each f = function
  | [] -> Ok ()
  | x :: rest ->
      let* () = f x in
      each f rest

(* Shown as it is, so it holds nothing that would break a line or hide. *)
let is_text ?(lines = false) ~longest text =
  String.length text <= longest
  && String.is_valid_utf_8 text
  && String.for_all
       (fun c -> (Char.code c >= 0x20 && c <> '\x7f') || (lines && c = '\n'))
       text

let is_name text =
  (not (String.equal (String.trim text) "")) && is_text ~longest:100 text

(* Haiku's own rule for a package's name, which has no hyphen. *)
let is_package name =
  (not (String.equal name ""))
  && String.length name <= 100
  && String.for_all
       (function
         | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' | '.' | '+' | '~' -> true
         | _ -> false)
       name

let is_id id =
  (not (String.equal id ""))
  && String.length id <= 64
  && String.for_all
       (function
         | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' -> true | _ -> false)
       id

let validate t =
  let packages = t.uninstall @ List.map (fun i -> i.package) t.install in
  let* () = check "id" (is_id t.id) in
  let* () = check "revision" (t.revision >= 1) in
  let* () = check "name" (is_name t.name) in
  let* () = check "author" (is_text ~longest:100 t.author) in
  let* () =
    check "description" (is_text ~lines:true ~longest:4000 t.description)
  in
  let* () =
    each
      (fun i -> check "list of packages to install" (is_name i.repository))
      t.install
  in
  check "list of packages"
    (List.compare_length_with packages max_items <= 0
    && List.for_all is_package packages
    && List.compare_lengths packages (List.sort_uniq String.compare packages)
       = 0)

(* JSON's objects, where a member that is not there has a default. *)

let member name fields = List.assoc_opt name fields

let fields part : Yojson.Safe.t option -> _ = function
  | None -> Ok []
  | Some (`Assoc fields) -> Ok fields
  | Some _ -> invalid part

let string name ~default object_ =
  match member name object_ with
  | None -> Ok default
  | Some (`String s) -> Ok s
  | Some _ -> invalid name

let int name object_ =
  match member name object_ with
  | Some (`Int n) -> Ok n
  | Some _ | None -> invalid name

let list name item object_ =
  match member name object_ with
  | None -> Ok []
  | Some (`List items) ->
      let rec go read = function
        | [] -> Ok (List.rev read)
        | one :: rest ->
            let* one = item one in
            go (one :: read) rest
      in
      go [] items
  | Some _ -> invalid name

let package_to_uninstall : Yojson.Safe.t -> _ = function
  | `String name -> Ok name
  | _ -> invalid "uninstall"

let package_to_install json =
  let* object_ = fields "install" (Some json) in
  let* package = string "package" ~default:"" object_ in
  let* repository = string "repository" ~default:"" object_ in
  Ok { package; repository }

(* zipc answers most damage with an error, and some with an exception. *)
let unzip f x =
  match f x with
  | Ok read -> Ok read
  | Error (_ : string) -> Error (`Remix `Unreadable)
  | exception Invalid_argument _ -> Error (`Remix `Unreadable)

let file archive name =
  match Option.map Zipc.Member.kind (Zipc.find name archive) with
  | Some (File file) -> unzip Zipc.File.to_binary_string file
  | Some Dir | None -> invalid ("picture " ^ name)

(* What format 1 holds. A name once here keeps its meaning. *)
let known =
  [
    "format";
    "id";
    "revision";
    "name";
    "author";
    "description";
    "icon";
    "preview";
    "uninstall";
    "install";
    "settings";
  ]

(* What a version before this one changed of the look, and none does now. *)
let dropped = [ "wallpaper"; "colors" ]

let of_recipe archive object_ =
  let* found = int "format" object_ in
  let* () =
    if found > format then Error (`Remix `Newer)
    else check "format" (found = format)
  in
  let* id = string "id" ~default:"" object_ in
  let* revision = int "revision" object_ in
  let* name = string "name" ~default:"" object_ in
  let* author = string "author" ~default:"" object_ in
  let* description = string "description" ~default:"" object_ in
  let picture part =
    match member part object_ with
    | None -> Ok None
    | Some (`String name) -> Result.map Option.some (file archive name)
    | Some _ -> invalid part
  in
  let* icon = picture "icon" in
  let* preview = picture "preview" in
  let* uninstall = list "uninstall" package_to_uninstall object_ in
  let* install = list "install" package_to_install object_ in
  let* settings = fields "settings" (member "settings" object_) in
  let names = List.map fst in
  let unsupported =
    List.filter (fun name -> not (List.mem name known)) (names object_)
    @ List.filter (fun name -> not (List.mem name dropped)) (names settings)
  in
  let* () = check "settings" (List.for_all is_name unsupported) in
  let t =
    {
      id;
      revision;
      name;
      author;
      description;
      icon;
      preview;
      uninstall;
      install;
      unsupported;
    }
  in
  let* () = validate t in
  Ok t

(* What its entries say they unpack to, before any is: unpacking one that
   says less than it holds is an error. *)
let unpacked archive =
  Zipc.fold
    (fun m total ->
      match Zipc.Member.kind m with
      | File file -> total + Zipc.File.decompressed_size file
      | Dir -> total)
    archive 0

let of_string bytes =
  if String.length bytes > max_size then Error (`Remix `Too_large)
  else
    let* archive = unzip Zipc.of_binary_string bytes in
    if unpacked archive > max_size then Error (`Remix `Too_large)
    else
      let* recipe =
        Result.map_error
          (fun _ -> `Remix `Unreadable)
          (file archive recipe_file)
      in
      if String.length recipe > max_recipe then Error (`Remix `Too_large)
      else
        match Yojson.Safe.from_string recipe with
        | `Assoc object_ -> of_recipe archive object_
        | _ -> Error (`Remix `Unreadable)
        | exception Yojson.Json_error _ -> Error (`Remix `Unreadable)

let to_recipe t : Yojson.Safe.t =
  let strings names = `List (List.map (fun name -> `String name) names) in
  let install i =
    `Assoc
      [ ("package", `String i.package); ("repository", `String i.repository) ]
  in
  let optional name =
    Option.fold ~none:[] ~some:(fun json -> [ (name, json) ])
  in
  `Assoc
    ([
       ("format", `Int format);
       ("id", `String t.id);
       ("revision", `Int t.revision);
       ("name", `String t.name);
       ("author", `String t.author);
       ("description", `String t.description);
     ]
    @ optional "icon" (Option.map (fun _ -> `String icon_file) t.icon)
    @ optional "preview" (Option.map (fun _ -> `String preview_file) t.preview)
    @ [
        ("uninstall", strings t.uninstall);
        ("install", `List (List.map install t.install));
      ])

let to_string t =
  let* () = validate t in
  let recipe = Yojson.Safe.pretty_to_string (to_recipe t) in
  let picture name =
    Option.fold ~none:[] ~some:(fun bytes -> [ (name, bytes) ])
  in
  let files =
    ((recipe_file, recipe) :: picture icon_file t.icon)
    @ picture preview_file t.preview
  in
  let total =
    List.fold_left (fun n (_, bytes) -> n + String.length bytes) 0 files
  in
  if String.length recipe > max_recipe || total > max_size then
    Error (`Remix `Too_large)
  else
    let zip =
      let* archive =
        List.fold_left
          (fun archive (path, bytes) ->
            let* archive = archive in
            let* file = Zipc.File.deflate_of_binary_string bytes in
            let* member = Zipc.Member.make ~path (File file) in
            Ok (Zipc.add member archive))
          (Ok Zipc.empty) files
      in
      Zipc.to_binary_string ~first:recipe_file archive
    in
    let* bytes =
      Result.map_error (fun (_ : string) -> `Remix `Unreadable) zip
    in
    if String.length bytes > max_size then Error (`Remix `Too_large)
    else Ok bytes
