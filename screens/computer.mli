(** The computer Bento runs on: all it reads of it and does to it, so that its
    screens can be tested with another. *)

module P := Package_kit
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
  refresh : string -> (unit, P.error) result;
  add_repository : string -> (string, P.error) result;
  remove_repository : string -> (unit, P.error) result;
  store : P.repository list -> Depot.t;
      (** What a store shows of the repositories' packages, as last fetched;
          {!load} files its entries by it. *)
  fetch_store : P.repository list -> string list;
      (** {!Depot.update}: fetches it anew, and is what went wrong. *)
  fetch : Depot.fetch;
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
  restart : unit -> (unit, S.error) result;
  settings : unit -> S.settings;
  set_settings : S.settings -> (unit, S.error) result;
}
(** {!System_update}. *)

type remixes = {
  add : string -> (Remix.t, Remixes.error) result;
  save : string -> Remix.t -> (unit, Remixes.error) result;
  new_id : unit -> string;  (** No other remix's. *)
  all : unit -> Remix.t list;
  delete : Remix.t -> (unit, Remixes.error) result;
  icon : Remix.t -> string option;
  preview : Remix.t -> string option;
  is_mine : Remix.t -> bool;  (** Whether it was made here. *)
  keep : Remix.t -> (unit, Remixes.error) result;
  changed : Remix.t -> (Remixes.changed, Remixes.error) result;
  set_changed : Remix.t -> Remixes.changed -> (unit, Remixes.error) result;
}
(** {!Remixes}. *)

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

val this : mono_clock:_ Eio.Time.Mono.t -> t
(** The one it runs on. *)
