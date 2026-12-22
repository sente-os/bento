module Package_kit = Guitype_haiku.Package_kit
module J = Wiretype

let servers = [ "https://depot.haiku-os.org"; "https://pkg.getsente.io" ]

type fetch = url:string -> string -> (unit, string) result

let ( let* ) = Result.bind
let ( / ) = Filename.concat

let host server =
  match String.index_opt server ':' with
  | Some i ->
      let rest = String.sub server (i + 3) (String.length server - i - 3) in
      String.map (function '/' -> '_' | c -> c) rest
  | None -> server

let read_file path =
  try Ok (In_channel.with_open_bin path In_channel.input_all)
  with Sys_error why -> Error why

let write_file path data =
  Out_channel.with_open_bin path (fun out -> Out_channel.output_string out data)

let rec make_folder path =
  if not (Sys.file_exists path) then begin
    make_folder (Filename.dirname path);
    try Sys.mkdir path 0o755 with Sys_error _ -> ()
  end

let gunzip data =
  let byte i = Char.code data.[i] in
  let length = String.length data in
  if length < 18 || byte 0 <> 0x1f || byte 1 <> 0x8b || byte 2 <> 8 then
    Error "not a gzip file"
  else
    let flags = byte 3 in
    let at = 10 in
    let at =
      if flags land 4 <> 0 then at + 2 + byte at + (byte (at + 1) lsl 8) else at
    in
    let past_zero at =
      match String.index_from_opt data at '\000' with
      | Some i -> i + 1
      | None -> length
    in
    let at = if flags land 8 <> 0 then past_zero at else at in
    let at = if flags land 16 <> 0 then past_zero at else at in
    let at = if flags land 2 <> 0 then at + 2 else at in
    if at >= length - 8 then Error "a gzip file cut short"
    else Zipc_deflate.inflate ~start:at ~len:(length - 8 - at) data

let untar data =
  let length = String.length data in
  let field at size =
    let raw = String.sub data at size in
    match String.index_opt raw '\000' with
    | Some i -> String.sub raw 0 i
    | None -> raw
  in
  let rec go at files =
    if at + 512 > length || data.[at] = '\000' then List.rev files
    else
      let name = field at 100 in
      let size =
        try int_of_string ("0o" ^ String.trim (field (at + 124) 12))
        with Failure _ -> 0
      in
      let prefix = field (at + 345) 155 in
      let path = if prefix = "" then name else prefix ^ "/" ^ name in
      let kind = data.[at + 156] in
      let files =
        if (kind = '0' || kind = '\000') && at + 512 + size <= length then
          (path, String.sub data (at + 512) size) :: files
        else files
      in
      go (at + 512 + ((size + 511) land lnot 511)) files
  in
  go 0 []

(* What the servers write, as far as it is read here. *)

type items = { items : J.Value.t list } [@@deriving wiretype]

type source = {
  code : string;
  identifier : string option;
  extra_identifiers : string list; [@default []]
}
[@@deriving wiretype] [@@rename_all camel]

type repository = { repository_sources : source list [@default []] }
[@@deriving wiretype] [@@rename_all camel]

type category = { code : string } [@@deriving wiretype]

type screenshot = { code : string; ordering : int [@default 0] }
[@@deriving wiretype]

type version = {
  title : string option; [@default None]
  major : string option; [@default None]
  minor : string option; [@default None]
  micro : string option; [@default None]
  pre_release : string option; [@default None]
  revision : int option; [@default None]
  payload_length : int option; [@default None]
}
[@@deriving wiretype] [@@rename_all camel]

type item = {
  name : string;
  is_desktop : bool; [@default false]
  pkg_categories : category list; [@default []]
  pkg_screenshots : screenshot list; [@default []]
  pkg_versions : version list; [@default []]
}
[@@deriving wiretype] [@@rename_all camel]

(* The items of a server's file, without any that is not what it should be:
   one such among thousands hides no other. *)
let items_of_gzip shape path =
  let* data = read_file path in
  let* text = gunzip data in
  match J.Json.decode items_shape text with
  | Error problems -> Error (path ^ ": " ^ J.Problem.list_to_string problems)
  | Ok { items } ->
      Ok
        (List.filter_map
           (fun item -> Result.to_option (J.of_value shape item))
           items)

let repositories_file folder server =
  folder / host server / "repositories.json.gz"

let packages_file folder server code = folder / host server / (code ^ ".json.gz")
let icons_folder folder server = folder / host server / "icons"
let screenshots_folder folder server = folder / host server / "screenshots"

(* The code of each source the server knows, by each identifier it goes by. *)
let sources repositories =
  List.concat_map
    (fun { repository_sources } ->
      List.concat_map
        (fun { code; identifier; extra_identifiers } ->
          List.map
            (fun identifier -> (identifier, code))
            (Option.to_list identifier @ extra_identifiers))
        repository_sources)
    repositories

(* The codes of the server's sources that are some of [repositories], each
   with the names of those it is. *)
let matched folder server (repositories : Package_kit.repository list) =
  match items_of_gzip repository_shape (repositories_file folder server) with
  | Error _ -> []
  | Ok offered ->
      let known = sources offered in
      let pairs =
        List.filter_map
          (fun (r : Package_kit.repository) ->
            Option.map
              (fun code -> (code, r.name))
              (List.assoc_opt r.identifier known))
          repositories
      in
      List.map
        (fun code ->
          ( code,
            List.filter_map
              (fun (c, name) -> if String.equal c code then Some name else None)
              pairs ))
        (List.sort_uniq String.compare (List.map fst pairs))

(* On a system thread: Haiku's server has thousands, and the window would stand
   still for them. *)
let unpack_icons archive ~into =
  Eio_unix.run_in_systhread @@ fun () ->
  let* data = read_file archive in
  let* tar = gunzip data in
  make_folder into;
  match
    List.iter
      (fun (path, data) ->
        match String.split_on_char '/' path with
        | [ "hicn"; name; "icon.hvif" ] -> write_file (into / name) data
        | _ -> ())
      (untar tar)
  with
  | () -> Ok ()
  | exception Sys_error why -> Error why

let update ~fetch ~folder repositories =
  List.filter_map
    (fun server ->
      let fetched url file =
        make_folder (Filename.dirname file);
        let part = file ^ ".part" in
        let* () = fetch ~url part in
        Sys.rename part file;
        Ok ()
      in
      let result =
        let* () =
          fetched
            (server ^ "/__repository/all-en.json.gz")
            (repositories_file folder server)
        in
        let codes = List.map fst (matched folder server repositories) in
        let* () =
          List.fold_left
            (fun result code ->
              let* () = result in
              fetched
                (Printf.sprintf "%s/__pkg/all-%s-en.json.gz" server code)
                (packages_file folder server code))
            (Ok ()) codes
        in
        if List.is_empty codes then Ok ()
        else
          let archive = folder / host server / "icons.tar.gz" in
          let* () = fetched (server ^ "/__pkgicon/all.tar.gz") archive in
          (* Where a page's are put as it opens. *)
          make_folder (screenshots_folder folder server);
          unpack_icons archive ~into:(icons_folder folder server)
      in
      match result with
      | Ok () -> None
      | Error why -> Some (Printf.sprintf "%s: %s" server why))
    servers

type package = {
  listing : Catalogue.listing;
  screenshots : string list;
  sizes : (string * int) list;  (** Of the package's file, by its version. *)
}

type known = {
  server : string;
  folder : string;
  repositories : string list;
  packages : (string, package) Hashtbl.t;
}

type t = known list

let empty = []

let category_of_code = function
  | "audio" -> Some Catalogue.Audio
  | "business" -> Some Catalogue.Business
  | "development" -> Some Catalogue.Development
  | "education" -> Some Catalogue.Education
  | "games" -> Some Catalogue.Games
  | "graphics" -> Some Catalogue.Graphics
  | "internetandnetwork" -> Some Catalogue.Internet
  | "productivity" -> Some Catalogue.Productivity
  | "scienceandmathematics" -> Some Catalogue.Science
  | "systemandutilities" -> Some Catalogue.System
  | "video" -> Some Catalogue.Video
  | _ -> None

(* As Package Kit writes it: ["1.0.0~beta1-2"]. *)
let version_text v =
  String.concat "." (List.filter_map Fun.id [ v.major; v.minor; v.micro ])
  ^ Option.fold ~none:"" ~some:(( ^ ) "~") v.pre_release
  ^ Option.fold ~none:"" ~some:(Printf.sprintf "-%d") v.revision

let package_of { is_desktop; pkg_categories; pkg_screenshots; pkg_versions; _ }
    =
  {
    listing =
      {
        title =
          List.find_map (fun ({ title; _ } : version) -> title) pkg_versions;
        desktop = is_desktop;
        categories =
          List.filter_map
            (fun ({ code } : category) -> category_of_code code)
            pkg_categories;
      };
    screenshots =
      List.map
        (fun ({ code; _ } : screenshot) -> code)
        (List.sort
           (fun a b -> Int.compare a.ordering b.ordering)
           pkg_screenshots);
    sizes =
      List.filter_map
        (fun v ->
          Option.map (fun size -> (version_text v, size)) v.payload_length)
        pkg_versions;
  }

(* Each file read, by its path, with when it was changed. *)
let read_before : (string, float * (string, package) Hashtbl.t) Hashtbl.t =
  Hashtbl.create 8

let packages_of path =
  match Unix.stat path with
  | exception Unix.Unix_error _ -> None
  | { st_mtime; _ } -> (
      match Hashtbl.find_opt read_before path with
      | Some (changed, table) when Float.equal changed st_mtime -> Some table
      | _ -> (
          match items_of_gzip item_shape path with
          | Error _ -> None
          | Ok items ->
              let table = Hashtbl.create 64 in
              List.iter
                (fun item -> Hashtbl.replace table item.name (package_of item))
                items;
              Hashtbl.replace read_before path (st_mtime, table);
              Some table))

let read ~folder repositories =
  List.concat_map
    (fun server ->
      List.filter_map
        (fun (code, repositories) ->
          Option.map
            (fun packages -> { server; folder; repositories; packages })
            (packages_of (packages_file folder server code)))
        (matched folder server repositories))
    servers

let find ?repository t name =
  let of_ k = Option.map (fun p -> (k, p)) (Hashtbl.find_opt k.packages name) in
  match repository with
  | Some r ->
      List.find_map
        (fun k ->
          if List.exists (String.equal r) k.repositories then of_ k else None)
        t
  | None -> List.find_map of_ t

let listing t ?repository name =
  match find ?repository t name with
  | Some (_, p) -> p.listing
  | None -> Catalogue.unlisted

let size t ?repository ~version name =
  Option.bind (find ?repository t name) (fun (_, p) ->
      List.assoc_opt version p.sizes)

let shot_file k code = screenshots_folder k.folder k.server / (code ^ ".png")

let pictures t ?repository name =
  match find ?repository t name with
  | None -> Catalogue.no_pictures
  | Some (k, p) ->
      let icon = icons_folder k.folder k.server / name in
      {
        Catalogue.no_pictures with
        icon = (if Sys.file_exists icon then Some icon else None);
        screenshots =
          List.filter Sys.file_exists (List.map (shot_file k) p.screenshots);
      }

let screenshots t ?repository name =
  match find ?repository t name with
  | None -> []
  | Some (k, p) ->
      List.map
        (fun code ->
          let file = shot_file k code in
          if Sys.file_exists file then Some file else None)
        p.screenshots

let missing t ?repository name =
  match find ?repository t name with
  | None -> []
  | Some (k, p) ->
      List.filter_map
        (fun code ->
          let file = shot_file k code in
          if Sys.file_exists file then None
          else
            Some (Printf.sprintf "%s/__pkgscreenshot/%s.png" k.server code, file))
        p.screenshots
