(** What Bento does with packages and repositories, and what is going on. What a
    [t] says is reactive: read where a view reads a signal, it is read again as
    it changes. What is done is done in fibers of its own, and goes on whatever
    page is shown.

    Whatever changes the system takes its turn: changes of packages and of
    repositories here, and the work on air/OS ({!System}), one at a time, in the
    order asked. Nothing that waits for a server holds a turn but the change
    that needs its answer: {!look_for_updates} and {!fetch_screenshots} hold up
    no change, however long a server takes. *)

module Package_kit := Guitype_haiku.Package_kit

type t

type repository_error =
  [ Package_kit.error
  | Known_repositories.error
  | `No_repository of string  (** The URL leads to none. *)
  | `No_address of string  (** What was typed is no repository's URL. *) ]

type asks = {
  go_on : text:string -> keep:string -> go:string -> grave:bool -> bool;
      (** {!Decision.Ask}: whether to go on. *)
  unsettled : System.t -> unit;
      (** Tells why no package can be changed while air/OS is
          {!System.unsettled}, and offers the way on. *)
  reopen : unit -> bool;
      (** Whether to open the new Bento now, that was just installed. *)
  repository_failed : repository_error -> unit;
}
(** What only the person can answer, or is to be told at once. Each is called in
    a fiber, where it may wait. *)

val make :
  Computer.t ->
  repositories:Package_kit.repository list ->
  entries:Catalogue.entry list ->
  asks:asks ->
  t
(** With what {!Computer.packages.load} gave.

    @raise Invalid_argument outside {!Guitype.App.run}. *)

val system : t -> System.t

(** {1 What there is} *)

val entries : t -> Catalogue.entry list
val find : t -> string -> Catalogue.entry option

val app : t -> Catalogue.entry -> string option
(** The path of an installed app's program. *)

val can_open : t -> Catalogue.entry -> bool
(** Whether {!open_app} starts anything: an installed app, but Bento, which runs
    already. *)

val open_app : t -> Catalogue.entry -> (unit, Guitype.Program.error) result

val can_donate : Catalogue.entry -> bool
(** Whether its page leads to {!donate}: an installed package Sente made, by its
    copyrights. *)

val donate : t -> (unit, Guitype.Program.error) result
(** Opens Sente's page on Ko-fi in the browser. *)

val pictures : t -> Catalogue.entry -> Catalogue.pictures
(** Those its repository carries, where that is on this computer, or else those
    a store has of it, as fetched. *)

type size =
  | Download of int  (** Of what is to be fetched to install or update it. *)
  | On_disk of int  (** Of its file, installed or kept. *)

val size : t -> Catalogue.entry -> size option
(** The bytes of the package's file, when that is known: a store tells it before
    it is fetched, and not every repository has one. *)

val screenshots : t -> Catalogue.entry -> string option list
(** Every screenshot of it, in order: none in the place of one a store has that
    is still to fetch. *)

val fetch_screenshots : t -> Catalogue.entry -> unit
(** Fetches those {!pictures} lacks, as its page opens. *)

(** {1 Changing packages} *)

type stage =
  | Waiting
  | Preparing  (** Working out what else the change takes along. *)
  | Checking  (** The repositories' checksums, fetched before anything. *)
  | Downloading of { package : string; fraction : float }
      (** The package's file. *)
  | Applying

type task = { change : Package_kit.change; stage : stage }

type failure = { attempted : Package_kit.change; why : string }
(** A change that did not come off, and why, for a person. *)

val request : ?ask:bool -> t -> Package_kit.change -> string list -> unit
(** Makes one change of the packages of these names together. To [ask] is for an
    uninstall that a slip of the mouse could start. What it takes away has a
    copy kept first, or does not go; and nothing is changed while air/OS is
    {!System.unsettled}, before its turn or once it comes. *)

val task : t -> string -> task option
(** What is being done to the package of this name. *)

val tasks : t -> (string * task) list
(** Each package's, by name. *)

val failure : t -> string -> failure option
(** Of the last change of the package of this name. *)

(** {1 Looking for updates} *)

type look = Not_yet | Looked | Failed of string

val look_for_updates : t -> unit
(** Asks each repository what it offers now, and the stores what they show of
    it, and looks for a release of air/OS. The first time, Sente's repository is
    added before, if the system has it neither enabled nor disabled; whoever
    deletes it is not given it again. *)

val last_look : t -> look

(** {1 Repositories} *)

type repository_work =
  | Idle
  | Looking  (** {!look_for_updates}. *)
  | Adding
  | Enabling of Catalogue.repository
  | Disabling of Catalogue.repository
  | Deleting of Catalogue.repository

val repository_work : t -> repository_work

val offered : t -> Package_kit.repository list
(** The system's repositories, each with what it offers. *)

val repositories : t -> Catalogue.repository list
(** The system's, and those it had, to be enabled again. *)

val unread_repositories : t -> Known_repositories.error option
(** Why those it had are not among {!repositories}, when they cannot be read. *)

val read_repositories : t -> unit
(** Reads anew those the system had, as another program may have changed them.
*)

val add_repository : t -> string -> on_added:(unit -> unit) -> unit
val enable : t -> Catalogue.repository -> unit

val disable : t -> Catalogue.repository -> unit
(** Takes it from the system, and keeps it to be enabled again. When it cannot
    be kept, it is not taken. *)

val delete : t -> Catalogue.repository -> unit
(** Takes it from the system, and forgets it; neither, when what is kept cannot
    be written. *)
