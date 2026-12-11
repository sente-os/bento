(** Copies of packages that are uninstalled, kept so that each can be installed
    again whatever becomes of where it came from, the network included. *)

type error = [ `Saved of string ]

val error_to_string : error -> string

val save :
  folder:string -> installed:string -> string list -> (unit, [> error ]) result
(** [save ~folder ~installed names] copies the files of the packages [names],
    found in the folder [installed], into [folder], each read again to see that
    it is whole, in place of a copy of another version. On an error nothing may
    be uninstalled: not all have a copy. *)

val files : folder:string -> string list
(** The copies there are, whole ones alone. *)
