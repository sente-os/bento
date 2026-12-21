(** air/OS itself: its releases, each a whole system, which version runs and
    which starts next. What System Updater does, by its own engine
    (engine/README.md).

    An update is downloaded and checked, then set to start in place of the
    version that runs, which stays installed: one that does not reach the
    desktop in two starts is left for the version before it, by the boot loader.
    Nothing the system runs changes before it restarts. *)

module Version = Version

val on_airos : bool
(** Whether Bento was built for air/OS. Elsewhere {!read} is [None], and nothing
    else here may be called. *)

type error = [ `System_update of string ]

val error_to_string : error -> string

type system = {
  title : string;
      (** The release installed: ["air/OS 26 October 2026, 09:15"]. *)
  revision : string;
  versions : Version.t list;  (** The current one first, then newest first. *)
  condition : Version.condition;
  paused : bool;
      (** Whether an update's download was stopped before its end: {!install}
          goes on from there. *)
}

type package = {
  name : string;
  from : string option;  (** None for one the update adds. *)
  to_ : string option;  (** None for one it takes away. *)
  size : string;  (** Of its download, [""] when it needs none. *)
}

type release = {
  id : string;
  title : string;
  revision : string;
  download : string;  (** How much of it this system lacks: ["53.2 MiB"]. *)
  notes : string;  (** What changed since the release installed. *)
  packages : package list;  (** What installing it changes. *)
}

val read : unit -> system option
(** The system as it is, without the network: none when it is no release of
    air/OS's. *)

type found =
  | Newest of { notes : string }
      (** The release installed, and what it changed since the one before it,
          [""] when the feed no longer says. *)
  | Newer of release

val check : unit -> (found, [> error ]) result
(** What the feed has against the release installed. An app of air/OS's that was
    uninstalled is not among a newer one's packages. *)

val install : string -> (unit, [> error | `Cancelled ]) result
(** [install id] downloads the release [id] and sets it to start next. While it
    downloads, {!cancel} or its fiber's cancellation stops it, and what it has
    downloaded stays for the next time; from then on neither does, and it is
    waited for. *)

val cancel : unit -> unit

val discard : unit -> (unit, [> error ]) result
(** Deletes what an {!install} that was stopped had downloaded, so the next
    begins anew. An error while one runs. *)

type progress = {
  doing : string option;  (** In words, once it has begun. *)
  fraction : float option;  (** From 0 to 1. *)
  stoppable : bool;  (** Whether {!cancel} still stops it. *)
}

val progress : unit -> progress
(** How far {!check} or {!install} has got. *)

val go_back : Version.t -> (unit, [> error ]) result
(** Makes a version the current one from the next start on. *)

val retry : unit -> (unit, [> error ]) result
(** Lets an update that did not start try again at the next one. *)

val keep_running : unit -> (unit, [> error ]) result
(** Makes the version that runs, when not the current one, current again. *)

val restart : unit -> (unit, [> error ]) result
(** Restarts the computer, each program asked to quit first. *)

type settings = {
  check_daily : bool;
  versions_to_keep : int;  (** How many older ones an update keeps. *)
}

val settings : unit -> settings
(** Off air/OS, none are kept: the engine's defaults, without a daily check. *)

val set_settings : settings -> (unit, [> error ]) result

val boot_check : unit -> (unit, [> error ]) result
(** What each start of the system runs: once the desktop has been up for half a
    minute, an update that started is kept, and one that did not is told of in a
    notification. Blocks, outside Eio. *)

val daily_check : unit -> (unit, [> error ]) result
(** What a network coming up runs: tells of a new release in a notification, if
    the settings say to and none was looked for today. Blocks, outside Eio. *)
