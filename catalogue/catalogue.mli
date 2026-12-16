(** What Bento offers: every package the repositories have, one entry a name,
    each marked with what is installed of it, and found by search. *)

module Package_kit := Guitype_haiku.Package_kit

type source =
  | Repository of string  (** Offered by the repository of this name. *)
  | Local  (** Installed, and offered by no repository. *)
  | Saved  (** Uninstalled, with a copy kept to install again. *)

type status =
  | Available
  | Installed of { version : string }
  | Updatable of { installed : string }
      (** Installed at [installed]; the entry's package is the newer one a
          repository offers. *)

type kind =
  | App
      (** A program with windows: it provides [app:], or a store says it is one,
          as of a game that is started from another app. *)
  | Tool  (** A command-line tool: it provides [cmd:], and no [app:]. *)
  | Other
      (** What a person seldom installs alone: libraries, development files, the
          system itself, firmware, fonts. *)

val kind_of : desktop:bool -> Package_kit.package -> kind
(** What a package is, from whether a store lists it as a [desktop] program,
    from what it provides and from its name: development, debug and source
    packages ([_devel], [_debuginfo], [_source]) and the system's ([haiku],
    [haiku_*], [airos_*]) are [Other] whatever they provide. *)

type category =
  | Audio
  | Business
  | Development
  | Education
  | Games
  | Graphics
  | Internet
  | Productivity
  | Science
  | System
  | Video
      (** HaikuDepot's categories, which Haiku's depot server gives its
          packages. *)

type listing = {
  title : string option;  (** What it is called: ["Caesar III"]. *)
  desktop : bool;  (** Whether it is a program a person opens. *)
  categories : category list;
}
(** What a store says of a package, which the package does not. *)

val unlisted : listing
(** What is known of a package no store lists. *)

type entry = {
  package : Package_kit.package;
  source : source;
  status : status;
  kind : kind;
  listed_as : string option;  (** Its title in a store. *)
  categories : category list;
      (** HaikuDepot's, as a depot server gives them: the first is the one it is
          filed under. *)
}

val categories : category list
(** Every category, in HaikuDepot's order. *)

val category_name : category -> string
(** What a person reads: ["Internet & network"]. *)

val category : entry -> category option
(** The category an entry is filed under, its first. *)

val app_name : Package_kit.package -> string option
(** The name of the app a package installs, as its [app:] says, with spaces for
    its underscores: ["caesar iii"] from [app:caesar_iii]. Haiku keeps a
    resolvable's name in lower case, whatever the package said. *)

val makers : Package_kit.package -> string list
(** Who made what a package holds: its copyrights' holders, without the years,
    as its vendor is only whoever packaged it. ["HaikuArchives Team"] from
    ["2014-2026 HaikuArchives Team"]. *)

val title : entry -> string
(** What Bento calls an entry: its title in a store, or else its app's name or
    its package's, with a capital: ["Caesar III"], ["Git"]. *)

val make :
  listing:(?repository:string -> string -> listing) ->
  compare:(string -> string -> int) ->
  repositories:Package_kit.repository list ->
  installed:Package_kit.package list ->
  saved:Package_kit.package list ->
  entry list
(** The entries in order of name, versions ordered by [compare]
    ([Package_kit.compare_versions]), each with the [listing] of its name, and
    of its repository if it is one's. A package offered by several repositories
    is the newest, whichever has it, as {!Package_kit.change} takes it: the
    first one's if they are as new. *)

val own : string
(** The name of Bento's own package. *)

val to_save :
  is_local:(string -> bool) -> entry list -> string list -> string list
(** [to_save ~is_local entries names] are those of [names], about to be
    uninstalled, that a copy is kept of: all but what a repository on this
    computer, as [is_local] says of its name, offers as new as it is. *)

val is_installed : entry -> bool
(** [Installed] or [Updatable]. *)

val matches : string -> string -> bool
(** Whether a text has each word of a query. *)

val finds : string -> entry -> bool
(** Whether every word of a query is found in an entry: in its package's name,
    its app's name, its summary or who made it ({!makers}), whatever the case. A
    query of no words finds every entry. *)

val search : string -> entry list -> entry list
(** [search query entries] are the entries {!finds} finds: those whose name
    starts with the query first, then those whose name holds it, then the rest,
    each in the order given. *)

val missing : string -> string option
(** [missing message] is what a package needs and no repository offers, if
    [message] is the solver's report of that: ["libffi"] from
    ["nothing provides lib:libffi>=3 needed by python3.10-3.10.19-1"]. *)

type pictures = {
  icon : string option;  (** Its app's, as Haiku draws icons. *)
  background : string option;  (** Made to head its page. *)
  logo : string option;  (** Over the background, in place of its name. *)
  screenshots : string list;  (** In order. *)
}
(** A package's pictures, each a file. *)

val no_pictures : pictures

val pictures : folder:string -> string -> pictures
(** [pictures ~folder name] is the pictures of the package [name] that the
    repository in [folder] carries, beside its packages: [pictures/<name>/], or
    [games/<name>/] for a native game, each with what it has of [icon.hvif],
    [background.jpg], [logo.png], and screenshots from [screenshot-1] on, [.png]
    or [.jpg]. *)

val banner : pictures -> string option
(** What heads the package's page: its background, or its first screenshot. *)

type repository = { name : string; url : string; enabled : bool }

val repositories :
  enabled:(string * string) list ->
  known:(string * string) list ->
  repository list
(** The repositories, in order of name, from names and URLs: those the system
    has, [enabled], and those [known] from before that it has not, each URL
    once. *)
