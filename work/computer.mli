(** The computer Bento runs on: all it reads of it and does to it, so that its
    screens can be tested with another. *)

module P := Guitype_haiku.Package_kit
module S := System_update

type packages = {
  load : unit -> (P.repository list * Catalogue.entry list, P.error) result;
  change :
    P.change ->
    string list ->
    confirm:(P.plan -> bool) ->
    on_progress:(P.progress -> unit) ->
    (unit, [ P.error | `Declined ]) result;
      (** {!Package_kit.change}, to which the copies {!save} kept are offered.
      *)
  save : string list -> (unit, Saved.error) result;
      (** Keeps a copy of installed packages. *)
  file_size : Catalogue.source -> P.package -> int option;
      (** The bytes of the package's file: of the copy {!save} kept, of one
          {!Saved}; else of the one installed, at this version. *)
  refresh : string -> (unit, P.error) result;
  add_repository : string -> (string, P.error) result;
  our_repository : string;
      (** The URL of Sente's repository, for this system. *)
  remove_repository : string -> (unit, P.error) result;
  store : P.repository list -> Depot.t;
      (** What a store shows of the repositories' packages, as last fetched;
          {!load} files its entries by it. *)
  fetch_store : P.repository list -> string list;
      (** {!Depot.update}: fetches it anew, and is what went wrong. *)
  fetch : Depot.fetch;
  known_repositories :
    unit -> ((string * string) list, Known_repositories.error) result;
      (** {!Known_repositories.read}. *)
  keep_repositories :
    (string * string) list -> (unit, Known_repositories.error) result;
      (** {!Known_repositories.write}. *)
  apps : unit -> string list;
      (** The files of the apps folder, each a program. *)
  start : string -> (unit, Guitype.Program.error) result;
      (** Launches a program, by its path. *)
}

type system = {
  on_airos : bool;
      (** Whether the rest may be called, but [read] and [settings]. *)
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
(** {!System_update}. *)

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
      (** Opens it in the browser the person prefers. *)
  wait : Mtime.Span.t -> unit;
  reopen : unit -> unit;  (** Ends Bento and opens the one installed now. *)
}

val apps_folder : string

val this :
  mono_clock:_ Eio.Time.Mono.t ->
  web:Guitype_web.t ->
  depot:string ->
  reopen:(unit -> unit) ->
  t
(** The one it runs on, keeping what the servers offer in the folder [depot]; to
    [reopen] is the program's. *)
