type t = (string * string) list

let of_text text =
  List.filter_map
    (fun pair ->
      match String.split_on_char '=' pair with
      | [ name; version ] -> Some (name, version)
      | _ -> None)
    (String.split_on_char ',' text)

let to_text t =
  String.concat "," (List.map (fun (name, version) -> name ^ "=" ^ version) t)

let mem t ~name ~version =
  List.exists (fun (n, v) -> String.equal n name && String.equal v version) t

let set t ~offered (entry : Catalogue.entry) skip =
  let is_offered (name, version) =
    List.exists
      (fun (e : Catalogue.entry) ->
        String.equal e.package.name name
        && String.equal e.package.version version)
      offered
  in
  let { name; version; _ } : Guitype_haiku.Package_kit.package =
    entry.package
  in
  let others =
    List.filter (fun (n, v) -> is_offered (n, v) && not (String.equal n name)) t
  in
  if skip then (name, version) :: others else others
