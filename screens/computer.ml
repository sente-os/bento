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
  refresh : string -> (unit, P.error) result;
  add_repository : string -> (string, P.error) result;
  remove_repository : string -> (unit, P.error) result;
  store : P.repository list -> Depot.t;
  fetch_store : P.repository list -> string list;
  fetch : Depot.fetch;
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
  wait : Mtime.Span.t -> unit;
  reopen : unit -> unit;
}

let copies = "/boot/system/non-packaged/data/Bento/Saved"
let installed_files = "/boot/system/packages"
let depot () = Filename.concat (Guitype.Files.folder Cache) "Bento/Depot"
let store repositories = Depot.read ~folder:(depot ()) repositories
let timeout = Mtime.Span.(10 * min)

let fetch web ~url file =
  match Guitype_web.download web ~timeout ~url file with
  | Ok Fetched -> Ok ()
  | Ok Not_found -> Error ("the server has no " ^ url)
  | Error (`Download why) -> Error why

let fetch_store web repositories =
  Depot.update ~fetch:(fetch web) ~folder:(depot ()) repositories

let load () =
  match (P.repositories (), P.installed ()) with
  | Ok repositories, Ok installed ->
      let saved = P.files (Saved.files ~folder:copies) in
      let store = store repositories in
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

let this ~mono_clock ~web ~reopen =
  {
    packages =
      {
        load;
        change;
        save;
        refresh = P.refresh;
        add_repository = P.add_repository;
        remove_repository = P.remove_repository;
        store;
        fetch_store = fetch_store web;
        fetch = fetch web;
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
    reopen;
  }
