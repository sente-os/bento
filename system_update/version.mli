(** The versions of air/OS installed side by side, any of which can start: the
    current one, and those that updates and package changes left. *)

type t = {
  state : string;  (** Names it to the system; [""] for the current one. *)
  title : string;  (** ["air/OS 26 October 2026, 09:15"]. *)
  revision : string;  (** Haiku's: ["hrev60207+1930"]. *)
  installed : string;  (** When it was replaced; [""] for the current one. *)
  release : string;  (** Its air/OS release, which several may be of. *)
  current : bool;  (** The one a start is of, unless asked otherwise. *)
  running : bool;
  bootable : bool;  (** Its system package is still there. *)
  failed : bool;  (** It was an update, and did not reach the desktop. *)
}

val one_a_release : t list -> t list
(** [one_a_release versions], newest first, is the newest of each release and
    the one that runs: each change of packages leaves one more of the same
    release, which a person need not see. *)

(** What the system is in the middle of. *)
type condition =
  | Current  (** Nothing: the current version runs. *)
  | Restart_needed  (** A change waits for the next start. *)
  | Did_not_start  (** An update did not, so the version before it runs. *)
  | Cut_short
      (** Installing an update was cut short, so the version before it runs. *)
  | Older  (** An older version runs, as asked. *)

val condition :
  running_current:bool ->
  restart_pending:bool ->
  trial:bool ->
  last_boot:string ->
  t list ->
  condition
(** [trial] says an update has yet to prove that it starts, and [last_boot] how
    the boot loader chose what runs, in its own words. *)
