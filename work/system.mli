(** The work on air/OS itself: its look for a release, and what is done to it.
    On Haiku there is none. What a [t] says is reactive: read where a view reads
    a signal, it is read again as it changes. *)

module S := System_update

type t

val make : Computer.system -> turns:Eio.Mutex.t -> wait:(unit -> unit) -> t
(** Work on the system and on packages takes [turns]. To [wait] is what passes
    between looks at how far an update has got. Called in a guitype program, as
    whatever is done here is, in fibers of its own.

    @raise Invalid_argument outside {!Guitype.App.run}. *)

val on_airos : t -> bool

(** {1 How it stands} *)

val system : t -> S.system option
(** None where this is not air/OS, and until it is read. *)

val condition : t -> S.Version.condition option

type look =
  | Not_yet
  | Looking
  | Newest of { notes : string }
  | Newer of S.release
  | Failed of string  (** What the last look for a release came to. *)

val last_look : t -> look
val looking : t -> bool

val newer : t -> S.release option
(** The release there is to install: none over a change that waits for a
    restart, or while an older version runs. *)

val unsettled : t -> bool
(** Whether the version that runs is not the one that is installed: a package
    would be changed in the other. *)

val paused : t -> bool
(** Whether what there is to install was begun, and stopped. *)

val pending : t -> bool
(** Whether there is anything of it to see to. *)

(** {1 What is being done} *)

type change =
  | Restarting
  | Removing_update
  | Repairing
  | Keeping_version
  | Going_back
  | Discarding

type work =
  | Idle
  | Waiting  (** An update, for its turn. *)
  | Installing of S.progress
      (** Its fraction is the last there was: between files the engine knows
          none, and a bar would come and go with each. *)
  | Changing of change

val work : t -> work
val is_idle : t -> bool

val fetched : t -> float option
(** How far the update's download got, while it runs and once it is paused. *)

val problem : t -> string option
(** Why the last of it failed. *)

(** {1 Doing it} *)

val look : t -> unit
(** Looks for a release, out of turn. Nothing on Haiku, or while it is looked
    for already or something is done to the system. *)

val install : t -> S.release -> unit
val pause : t -> unit
val discard : t -> unit
val restart : t -> unit

val retry : t -> unit
(** Restarts into the update that did not start, once more. *)

val keep_running :
  t -> [ `Removing_update | `Repairing | `Keeping_version ] -> unit
(** Makes the version that runs the current one again, which is called by what
    it mends. *)

val go_back : t -> S.Version.t -> unit

(** {1 Settings} *)

val settings : t -> S.settings
val set_settings : t -> S.settings -> unit
