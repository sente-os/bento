(** What a store shows of a package that its repository does not carry: its
    title, categories, icon and screenshots, as a depot server gives them to
    HaikuDepot, in the bulk files of Haiku's
    [src/apps/haikudepot/server/schema]. A server's files are kept in a folder
    of their own and read from there, so what was fetched last is shown until
    the next time. *)

module Package_kit := Guitype_haiku.Package_kit

val servers : string list
(** Haiku's, which knows HaikuPorts and a few more, and pkg.getsente.io, which
    knows ours. *)

type fetch = url:string -> string -> (unit, string) result
(** Downloads a URL into a file, whole or not at all. *)

val update :
  fetch:fetch -> folder:string -> Package_kit.repository list -> string list
(** [update ~fetch ~folder repositories] fetches into [folder] what each server
    has for [repositories]: the repositories it knows, the packages of each of
    those that is one of [repositories], and its icons. It is what went wrong, a
    server at a time; a server that failed keeps what it had. Called from an Eio
    fiber: it unpacks on a system thread. *)

type t

val empty : t

val read : folder:string -> Package_kit.repository list -> t
(** What {!update} fetched into [folder] for [repositories]. A file read before
    and unchanged since is not read again. *)

val listing : t -> ?repository:string -> string -> Catalogue.listing
(** The title and categories of the package of this name, and whether it is a
    desktop program: for one of a repository, that repository's alone, as
    HaikuPorts' [maps] is not ours; else the first server's that knows it.
    HaikuDepot's [fonts] is none of Bento's. *)

val size : t -> ?repository:string -> version:string -> string -> int option
(** The bytes of the package's file, found as {!listing} finds it: none unless
    the store has this version of it, ["1.0-1"]. *)

val pictures : t -> ?repository:string -> string -> Catalogue.pictures
(** The icon and the screenshots of the package, found as {!listing} finds it,
    that are here already. *)

val screenshots : t -> ?repository:string -> string -> string option list
(** Every screenshot of the package, found as {!listing} finds it, in order:
    none in the place of one still to fetch. *)

val missing : t -> ?repository:string -> string -> (string * string) list
(** The screenshots of the package, found as {!listing} finds it, still to
    fetch, each its URL and the file {!pictures} looks for it in. *)

val gunzip : string -> (string, string) result
(** The bytes a gzip file holds. *)

val untar : string -> (string * string) list
(** The files a tar file holds, each its path and its bytes. *)
