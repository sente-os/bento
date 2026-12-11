type error = [ `Remixes of string ]

let error_to_string (`Remixes why) = why

type changed = { installed : string list; uninstalled : string list }

let unchanged = { installed = []; uninstalled = [] }
let is_unchanged c = List.is_empty c.installed && List.is_empty c.uninstalled
let ( let* ) = Result.bind
let suffix = ".remix"

(* A remix's id was checked as it was read: it is letters, digits and
   hyphens, so it names a file in the folder and nowhere else. *)
let file ~folder (r : Remix.t) suffix = Filename.concat folder (r.id ^ suffix)

let rec make_folder path =
  if not (Sys.file_exists path) then begin
    make_folder (Filename.dirname path);
    Sys.mkdir path 0o755
  end

let guarded f =
  match f () with
  | result -> result
  | exception Sys_error why -> Error (`Remixes why)

let read path = In_channel.with_open_bin path In_channel.input_all

(* Whole or not at all. *)
let write path bytes =
  make_folder (Filename.dirname path);
  let part = path ^ ".part" in
  Out_channel.with_open_bin part (fun c -> Out_channel.output_string c bytes);
  Sys.rename part path

let remove path = if Sys.file_exists path then Sys.remove path

let remix_of path =
  let size = In_channel.with_open_bin path In_channel.length in
  if Int64.compare size (Int64.of_int Remix.max_size) > 0 then
    Error (`Remixes (Remix.error_to_string (`Remix `Too_large)))
  else
    let bytes = read path in
    Result.map
      (fun remix -> (remix, bytes))
      (Result.map_error
         (fun e -> `Remixes (Remix.error_to_string e))
         (Remix.of_string bytes))

let preview_file ~folder r = file ~folder r ".jpg"

(* Named by its bytes too: a window draws a file it has drawn as it was. *)
let icon_file ~folder r bytes =
  file ~folder r
    (Printf.sprintf ".%s.icon" (Digest.to_hex (Digest.string bytes)))

let remove_icons ~folder (r : Remix.t) =
  if Sys.file_exists folder then
    Array.iter
      (fun name ->
        if
          String.starts_with ~prefix:(r.id ^ ".") name
          && Filename.check_suffix name ".icon"
        then remove (Filename.concat folder name))
      (Sys.readdir folder)

(* Empty, beside one that came from a file. *)
let theirs_file ~folder r = file ~folder r ".theirs"
let is_mine ~folder r = not (Sys.file_exists (theirs_file ~folder r))

let put ~folder (remix : Remix.t) bytes =
  write (file ~folder remix suffix) bytes;
  remove_icons ~folder remix;
  Option.iter
    (fun picture -> write (icon_file ~folder remix picture) picture)
    remix.icon;
  match remix.preview with
  | Some picture -> write (preview_file ~folder remix) picture
  | None -> remove (preview_file ~folder remix)

let add ~folder path =
  guarded @@ fun () ->
  let* remix, bytes = remix_of path in
  if not (Sys.file_exists (file ~folder remix suffix)) then
    write (theirs_file ~folder remix) "";
  put ~folder remix bytes;
  Ok remix

let bytes_of r =
  Result.map_error
    (fun e -> `Remixes (Remix.error_to_string e))
    (Remix.to_string r)

let keep ~folder r =
  guarded @@ fun () ->
  let* bytes = bytes_of r in
  put ~folder r bytes;
  Ok ()

let save path r =
  guarded @@ fun () ->
  let* bytes = bytes_of r in
  write path bytes;
  Ok ()

let all ~folder =
  let files =
    match Sys.readdir folder with
    | files -> Array.to_list files
    | exception Sys_error _ -> []
  in
  List.filter (String.ends_with ~suffix) files
  |> List.filter_map (fun name ->
      match guarded (fun () -> remix_of (Filename.concat folder name)) with
      | Ok (remix, _) -> Some remix
      | Error (`Remixes _) -> None)
  |> List.sort (fun (a : Remix.t) (b : Remix.t) -> String.compare a.name b.name)

let delete ~folder r =
  guarded @@ fun () ->
  remove_icons ~folder r;
  List.iter
    (fun suffix -> remove (file ~folder r suffix))
    [ ".jpg"; ".wallpaper"; ".theirs"; suffix ];
  Ok ()

let preview ~folder r =
  let path = preview_file ~folder r in
  if Sys.file_exists path then Some path else None

let icon ~folder (r : Remix.t) =
  Option.bind r.icon (fun bytes ->
      let path = icon_file ~folder r bytes in
      if Sys.file_exists path then Some path else None)

let changed_file ~folder r = file ~folder r ".changed"

let changed ~folder r =
  guarded @@ fun () ->
  let path = changed_file ~folder r in
  let unreadable =
    Error (`Remixes "What the remix changed could not be read.")
  in
  if not (Sys.file_exists path) then Ok unchanged
  else
    match Yojson.Safe.from_string (read path) with
    | exception Yojson.Json_error _ -> unreadable
    | `Assoc fields -> (
        let names field =
          match List.assoc_opt field fields with
          | Some (`List items) ->
              let names =
                List.filter_map
                  (function `String name -> Some name | _ -> None)
                  items
              in
              if List.compare_lengths names items = 0 then Some names else None
          | Some _ | None -> None
        in
        match (names "installed", names "uninstalled") with
        | Some installed, Some uninstalled -> Ok { installed; uninstalled }
        | (Some _ | None), _ -> unreadable)
    | _ -> unreadable

let set_changed ~folder r c =
  guarded @@ fun () ->
  let path = changed_file ~folder r in
  let names list = `List (List.map (fun name -> `String name) list) in
  if is_unchanged c then remove path
  else
    write path
      (Yojson.Safe.to_string
         (`Assoc
            [
              ("installed", names c.installed);
              ("uninstalled", names c.uninstalled);
            ]));
  Ok ()
