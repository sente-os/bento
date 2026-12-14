(** What Haiku's Package Kit knows, and what it does: the packages each
    configured repository offers, read from its local cache, the packages
    installed, and installing and uninstalling them. A change, {!refresh} and
    {!add_repository} alone touch the network. *)

type package = {
  name : string;
  version : string;
  summary : string;
  description : string;
  urls : string list;  (** Its home page first, where it has one. *)
  provides : string list;
      (** What it provides, by name: ["cmd:git"], ["lib:libz"], ["app:Bento"]
          and its own name. *)
  copyrights : string list;
      (** Who holds its copyrights, with the years:
          ["2014-2026 HaikuArchives Team"]. *)
  licenses : string list;  (** The licences it is under, by name. *)
}

type repository = {
  name : string;
  base_url : string;
  identifier : string;
      (** Haiku's name for what it holds, the same at each of its mirrors:
          ["tag:haikuports.org,2013:repositories/haikuports/master/x86_64"]. *)
  packages : package list;
}

type error = [ `Package_kit of string ]

val error_to_string : error -> string

val repositories : unit -> (repository list, [> error ]) result
(** The configured repositories, in pkgman's order, each with the packages of
    its cache. A repository never fetched has none. *)

val local_folder : string -> string option
(** [local_folder url] is the folder a repository at [url] is in, when it is on
    this computer: a path or a [file://] URL. *)

val installed : unit -> (package list, [> error ]) result
(** The packages active in the system and in the user's home. *)

val files : string list -> package list
(** The packages in package files: none for a file that is not one. *)

val refresh : string -> (unit, [> error ]) result
(** [refresh name] fetches the repository [name]'s cache again, as
    [pkgman refresh] does: what it offers now. Waits on a system thread, so it
    is called from an Eio fiber, which goes on meanwhile. *)

val add_repository : string -> (string, [> error ]) result
(** [add_repository url] adds the repository at [url] to the system's, as
    [pkgman add-repo] does, and refreshes it: its name, as its repo.info gives
    it. Called from an Eio fiber, as {!refresh}. *)

val remove_repository : string -> (unit, [> error ]) result
(** [remove_repository name] drops the repository [name], as [pkgman drop-repo]
    does: what it installed stays, but is no longer updated from it. Called from
    an Eio fiber, as {!refresh}. *)

val compare_versions : string -> string -> int
(** Package Kit's order of two versions as packages write them, ["1.2-10"] after
    ["1.2-9"]: negative, zero or positive. *)

type change = Install | Uninstall | Update

type plan = { install : string list; uninstall : string list }
(** Everything a change activates and deactivates: what was asked for and what
    it takes along. *)

type progress =
  | Downloading of { package : string; fraction : float }
      (** [fraction] from 0 to 1. The repositories' checksums are fetched first,
          as packages are. *)
  | Applying  (** Handed to package_daemon, which activates it at once. *)

val change :
  ?offered:string list ->
  change ->
  string list ->
  confirm:(plan -> bool) ->
  on_progress:(progress -> unit) ->
  (unit, [> error | `Declined ]) result
(** [change Install names ~confirm ~on_progress] installs the packages [names]
    in the system, with whatever they need, as [pkgman install] does after
    refreshing the repositories; [Uninstall] removes them and whatever needs
    them; [Update] replaces installed ones with the newest a repository offers,
    as [pkgman update] does. Before anything is fetched or changed, [confirm] is
    given the plan, and the change goes on only if it answers [true]; otherwise
    [Error `Declined]. A change already made succeeds without a plan.

    [offered] are package files an install may take too, as if a repository had
    them.

    It runs on a thread of its own: the calling fiber waits, within Eio, and the
    others go on. Cancelled before it is confirmed, it is declined; after, it is
    let finish, since a transaction is not stopped half way. *)
