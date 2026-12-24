module P = Guitype_haiku.Package_kit
module S = System_update

type packages = {
  load : unit -> (P.repository list * Catalogue.entry list, P.error) result;
  change :
    P.change ->
    string list ->
    confirm:(P.plan -> bool) ->
    on_progress:(P.progress -> unit) ->
    (unit, [ P.error | `Declined ]) result;
  save : string list -> (unit, Saved.error) result;
  file_size : Catalogue.source -> P.package -> int option;
  refresh : string -> (unit, P.error) result;
  add_repository : string -> (string, P.error) result;
  our_repository : string;
  remove_repository : string -> (unit, P.error) result;
  store : P.repository list -> Depot.t;
  fetch_store : P.repository list -> string list;
  fetch : Depot.fetch;
  known_repositories :
    unit -> ((string * string) list, Known_repositories.error) result;
  keep_repositories :
    (string * string) list -> (unit, Known_repositories.error) result;
  apps : unit -> string list;
  start : string -> (unit, Guitype.Program.error) result;
}

type system = {
  on_airos : bool;
  read : unit -> S.system option;
  check : unit -> (S.found, S.error) result;
  install : string -> (unit, [ S.error | `Cancelled ]) result;
  cancel : unit -> unit;
  progress : unit -> S.progress;
  go_back : S.Version.t -> (unit, S.error) result;
  retry : unit -> (unit, S.error) result;
  keep_running : unit -> (unit, S.error) result;
  discard : unit -> (unit, S.error) result;
  restart : unit -> (unit, S.error) result;
  settings : unit -> S.settings;
  set_settings : S.settings -> (unit, S.error) result;
}

type t = {
  packages : packages;
  system : system;
  flag :
    string ->
    default:bool ->
    bool Guitype.Reactive.accessor
    * (bool -> (unit, Guitype.Setting.error) result);
  text :
    string ->
    default:string ->
    string Guitype.Reactive.accessor
    * (string -> (unit, Guitype.Setting.error) result);
  open_url : string -> (unit, Guitype.Program.error) result;
  wait : Mtime.Span.t -> unit;
  reopen : unit -> unit;
}

let copies = "/boot/system/non-packaged/data/Bento/Saved"
let apps_folder = "/boot/system/apps"
let installed_files = "/boot/system/packages"
let store ~depot repositories = Depot.read ~folder:depot repositories
let timeout = Mtime.Span.(10 * min)

let fetch web ~url file =
  match Guitype_web.download web ~timeout ~url file with
  | Ok Fetched -> Ok ()
  | Ok Not_found -> Error ("the server has no " ^ url)
  | Error (`Download why) -> Error why

let fetch_store web ~depot repositories =
  Depot.update ~fetch:(fetch web) ~folder:depot repositories

let load ~depot () =
  match (P.repositories (), P.installed ()) with
  | Ok repositories, Ok installed ->
      let saved = P.files (Saved.files ~folder:copies) in
      let store = store ~depot repositories in
      Ok
        ( repositories,
          Catalogue.make ~listing:(Depot.listing store)
            ~compare:P.compare_versions ~repositories ~installed ~saved )
  | (Error _ as e), _ | _, (Error _ as e) -> e

let change (change : P.change) names ~confirm ~on_progress =
  let offered =
    match change with
    | Install -> Saved.files ~folder:copies
    | Uninstall | Update -> []
  in
  P.change ~offered change names ~confirm ~on_progress

let save names =
  Eio_unix.run_in_systhread (fun () ->
      Saved.save ~folder:copies ~installed:installed_files names)

(* A file is named for its package, its version and its architecture. *)
let file_size (source : Catalogue.source) (p : P.package) =
  let prefix = Printf.sprintf "%s-%s-" p.name p.version in
  List.find_map
    (fun folder ->
      match Sys.readdir folder with
      | exception Sys_error _ -> None
      | files ->
          Option.bind
            (Array.find_opt (String.starts_with ~prefix) files)
            (fun file ->
              match Unix.stat (Filename.concat folder file) with
              | { st_size; _ } -> Some st_size
              | exception Unix.Unix_error _ -> None))
    (match source with
    | Saved -> [ copies ]
    | Repository _ | Local -> [ installed_files; "/boot/home/config/packages" ])

let apps () =
  match Sys.readdir apps_folder with
  | files -> Array.to_list files
  | exception Sys_error _ -> []

(* Bento is built for these two systems alone, and each has packages of its
   own. *)
let our_repository =
  "https://pkg.getsente.io/"
  ^ if S.on_airos then "airos/arm64" else "haiku/x86_64"

(* Repositories preferences' own file. *)
let known_file () =
  Result.map
    (fun settings -> Filename.concat settings "Repositories_settings")
    (Guitype.Files.folder Settings)

let this ~mono_clock ~web ~depot ~reopen =
  {
    packages =
      {
        load = load ~depot;
        change;
        save;
        file_size;
        refresh = P.refresh;
        add_repository = P.add_repository;
        our_repository;
        remove_repository = P.remove_repository;
        store = store ~depot;
        fetch_store = fetch_store web ~depot;
        fetch = fetch web;
        known_repositories =
          (fun () -> Result.bind (known_file ()) Known_repositories.read);
        keep_repositories =
          (fun known ->
            Result.bind (known_file ()) (fun file ->
                Known_repositories.write file known));
        apps;
        start = (fun path -> Guitype.Program.start path);
      };
    system =
      {
        on_airos = S.on_airos;
        read = S.read;
        check = S.check;
        install = S.install;
        cancel = S.cancel;
        progress = S.progress;
        go_back = S.go_back;
        retry = S.retry;
        keep_running = S.keep_running;
        discard = S.discard;
        restart = S.restart;
        settings = S.settings;
        set_settings = S.set_settings;
      };
    flag = Guitype.Setting.flag;
    text = Guitype.Setting.text;
    wait = Eio.Time.Mono.sleep_span mono_clock;
    open_url = (fun url -> Guitype.Program.open_url url);
    reopen;
  }
