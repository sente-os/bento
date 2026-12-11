let read path =
  match Yojson.Safe.from_file path with
  | `Assoc fields -> Some fields
  | _ -> None
  | exception (Sys_error _ | Yojson.Json_error _) -> None

let string name fields =
  match List.assoc_opt name fields with
  | Some (`String s) -> Some s
  | Some _ | None -> None

let packages ~release ~records =
  let ( let* ) = Option.bind in
  let* installed = read release in
  let* id = string "id" installed in
  let* record = read (Filename.concat records (id ^ ".json")) in
  match List.assoc_opt "packages" record with
  | Some (`List packages) ->
      Some
        (List.filter_map
           (function `Assoc package -> string "name" package | _ -> None)
           packages)
  | Some _ | None -> None
