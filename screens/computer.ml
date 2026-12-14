module P = Package_kit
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
  restart : unit -> (unit, S.error) result;
  settings : unit -> S.settings;
  set_settings : S.settings -> (unit, S.error) result;
}

type remixes = {
  add : string -> (Remix.t, Remixes.error) result;
  save : string -> Remix.t -> (unit, Remixes.error) result;
  new_id : unit -> string;
  all : unit -> Remix.t list;
  delete : Remix.t -> (unit, Remixes.error) result;
  icon : Remix.t -> string option;
  preview : Remix.t -> string option;
  is_mine : Remix.t -> bool;
  keep : Remix.t -> (unit, Remixes.error) result;
  changed : Remix.t -> (Remixes.changed, Remixes.error) result;
  set_changed : Remix.t -> Remixes.changed -> (unit, Remixes.error) result;
}

type t = {
  packages : packages;
  remixes : remixes;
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
}

let copies = "/boot/system/non-packaged/data/Bento/Saved"
let installed_files = "/boot/system/packages"
let depot () = Filename.concat (Guitype.Files.folder Cache) "Bento/Depot"
let store repositories = Depot.read ~folder:(depot ()) repositories

let fetch_store repositories =
  Depot.update ~fetch:Net.fetch ~folder:(depot ()) repositories

let load () =
  match (P.repositories (), P.installed ()) with
  | Ok repositories, Ok installed ->
      let saved = P.files (Saved.files ~folder:copies) in
      let store = store repositories in
      Ok
        ( repositories,
          Catalogue.make ~categories:(Depot.categories store)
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

let remix_type = "application/x-vnd.sente-remix"

let new_id () =
  let bytes =
    In_channel.with_open_bin "/dev/urandom" (fun random ->
        Option.value (In_channel.really_input_string random 16) ~default:"")
  in
  String.concat ""
    (List.map
       (fun c -> Printf.sprintf "%02x" (Char.code c))
       (List.of_seq (String.to_seq bytes)))

let this ~mono_clock =
  let folder = Filename.concat (Guitype.Files.folder Data) "Bento/Remixes" in
  {
    remixes =
      {
        add = Remixes.add ~folder;
        save =
          (fun path remix ->
            Result.map
              (fun () ->
                (* Found out by its contents anyway. *)
                match Guitype.Haiku.File_type.set ~type_:remix_type path with
                | Ok () | Error _ -> ())
              (Remixes.save path remix));
        new_id;
        all = (fun () -> Remixes.all ~folder);
        delete = Remixes.delete ~folder;
        icon = Remixes.icon ~folder;
        preview = Remixes.preview ~folder;
        is_mine = Remixes.is_mine ~folder;
        keep = Remixes.keep ~folder;
        changed = Remixes.changed ~folder;
        set_changed = Remixes.set_changed ~folder;
      };
    packages =
      {
        load;
        change;
        save;
        refresh = P.refresh;
        add_repository = P.add_repository;
        remove_repository = P.remove_repository;
        store;
        fetch_store;
        fetch = Net.fetch;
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
        restart = S.restart;
        settings = S.settings;
        set_settings = S.set_settings;
      };
    flag = Guitype.Setting.flag;
    text = Guitype.Setting.text;
    wait = Eio.Time.Mono.sleep_span mono_clock;
  }
