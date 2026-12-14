type package = {
  name : string;
  version : string;
  summary : string;
  description : string;
  urls : string list;
  provides : string list;
  copyrights : string list;
  licenses : string list;
}

type repository = {
  name : string;
  base_url : string;
  identifier : string;
  packages : package list;
}

type error = [ `Package_kit of string ]

let error_to_string (`Package_kit message) = "Package Kit: " ^ message

external read_repositories : unit -> (repository list, string) result
  = "package_kit_repositories"

external read_installed : unit -> (package list, string) result
  = "package_kit_installed"

let repositories () =
  Result.map_error (fun m -> `Package_kit m) (read_repositories ())

let local_folder url =
  if String.starts_with ~prefix:"/" url then Some url
  else if String.starts_with ~prefix:"file://" url then
    Some (String.sub url 7 (String.length url - 7))
  else None

let installed () =
  Result.map_error (fun m -> `Package_kit m) (read_installed ())

external files : string list -> package list = "package_kit_files"

external refresh_blocking : string -> (unit, string) result
  = "package_kit_refresh"

external add_blocking : string -> (string, string) result
  = "package_kit_add_repository"

external remove_blocking : string -> (unit, string) result
  = "package_kit_drop_repository"

(* Each fetches or writes, so it waits on a system thread, never the fiber's. *)
let off_fiber f argument =
  Result.map_error
    (fun m -> `Package_kit m)
    (Eio_unix.run_in_systhread (fun () -> f argument))

let refresh name = off_fiber refresh_blocking name
let add_repository url = off_fiber add_blocking url
let remove_repository name = off_fiber remove_blocking name

type change = Install | Uninstall | Update
type plan = { install : string list; uninstall : string list }

type progress =
  | Downloading of { package : string; fraction : float }
  | Applying

external compare_versions : string -> string -> int
  = "package_kit_compare_versions"

external change_start :
  Unix.file_descr -> int -> string list -> string list -> int
  = "package_kit_change_start"

external change_poll : int -> Raw.t list = "package_kit_change_poll"
external change_decide : int -> bool -> unit = "package_kit_change_decide"
external change_finish : int -> unit = "package_kit_change_finish"

let change ?(offered = []) kind names ~confirm ~on_progress =
  let r, w = Unix.pipe ~cloexec:true () in
  Fun.protect ~finally:(fun () ->
      Unix.close r;
      Unix.close w)
  @@ fun () ->
  let kind = match kind with Install -> 0 | Uninstall -> 1 | Update -> 2 in
  let job = change_start w kind names offered in
  Fun.protect ~finally:(fun () -> change_finish job) @@ fun () ->
  let buffer = Bytes.create 64 in
  let rec handle = function
    | [] -> None
    | Raw.Finished None :: _ -> Some (Ok ())
    | Raw.Finished (Some message) :: _ -> Some (Error (`Package_kit message))
    | Raw.Declined :: _ -> Some (Error `Declined)
    | Raw.Planned (install, uninstall) :: rest ->
        change_decide job (confirm { install; uninstall });
        handle rest
    | Raw.Downloading (package, fraction) :: rest ->
        on_progress (Downloading { package; fraction });
        handle rest
    | Raw.Applying :: rest ->
        on_progress Applying;
        handle rest
  in
  let rec wait () =
    Eio_unix.await_readable r;
    ignore (Unix.read r buffer 0 (Bytes.length buffer) : int);
    match handle (change_poll job) with
    | Some result -> result
    | None -> wait ()
  in
  wait ()
