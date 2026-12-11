type error = [ `Saved of string ]

let error_to_string (`Saved why) = why
let suffix = ".hpkg"

(* name-version-revision-architecture.hpkg; a name has no hyphen. *)
let is_of name file =
  String.starts_with ~prefix:(name ^ "-") file && String.ends_with ~suffix file

let listed folder =
  match Sys.readdir folder with
  | files -> List.sort String.compare (Array.to_list files)
  | exception Sys_error _ -> []

let files ~folder =
  List.filter (String.ends_with ~suffix) (listed folder)
  |> List.map (Filename.concat folder)

let rec make_folder path =
  if not (Sys.file_exists path) then begin
    make_folder (Filename.dirname path);
    Sys.mkdir path 0o755
  end

(* To the disk before it counts: the original is removed next. *)
let copy source target =
  In_channel.with_open_bin source @@ fun input ->
  Out_channel.with_open_bin target @@ fun output ->
  let buffer = Bytes.create 65536 in
  let rec go () =
    match In_channel.input input buffer 0 (Bytes.length buffer) with
    | 0 -> ()
    | n ->
        Out_channel.output output buffer 0 n;
        go ()
  in
  go ();
  Out_channel.flush output;
  Unix.fsync (Unix.descr_of_out_channel output)

let same a b =
  Digest.BLAKE256.equal (Digest.BLAKE256.file a) (Digest.BLAKE256.file b)

let remove path =
  match Sys.remove path with () -> () | exception Sys_error _ -> ()

let keep ~folder ~installed name file =
  let source = Filename.concat installed file in
  let target = Filename.concat folder file in
  let part = target ^ ".part" in
  if Sys.file_exists target && same source target then Ok ()
  else
    Fun.protect ~finally:(fun () -> remove part) @@ fun () ->
    copy source part;
    if same source part then begin
      Sys.rename part target;
      List.iter
        (fun other ->
          if is_of name other && not (String.equal other file) then
            remove (Filename.concat folder other))
        (listed folder);
      Ok ()
    end
    else Error (`Saved (Printf.sprintf "the copy of %s was not whole" name))

let save ~folder ~installed names =
  let here = listed installed in
  let one name =
    match List.filter (is_of name) here with
    | [ file ] -> keep ~folder ~installed name file
    | [] -> Error (`Saved (Printf.sprintf "the file of %s was not found" name))
    | _ :: _ :: _ ->
        Error (`Saved (Printf.sprintf "%s has more than one file" name))
  in
  match
    make_folder folder;
    List.fold_left
      (fun result name -> Result.bind result (fun () -> one name))
      (Ok ()) names
  with
  | result -> result
  | exception Sys_error why -> Error (`Saved why)
  | exception Unix.Unix_error (e, _, _) -> Error (`Saved (Unix.error_message e))
