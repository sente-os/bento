(** A remix: changes to a system that one person shares with another, as a file.
    It names packages, and holds nothing that runs. Read from a file, which may
    be anyone's, it has been checked.

    A file of any earlier version is read for ever (test/samples). One of a
    later version is read too, without what it adds, unless it is of a later
    format, which is only for what would be wrong to leave out. *)

type install = {
  package : string;
  repository : string;  (** By name: one the system must already have. *)
}

type t = {
  id : string;  (** The same in every revision of a remix. *)
  revision : int;  (** From 1. *)
  name : string;
  author : string;  (** As it claims: [""] when it does not say. *)
  description : string;
  icon : string option;  (** A picture file's bytes, not looked into. *)
  preview : string option;  (** A picture file's bytes, not looked into. *)
  uninstall : string list;
  install : install list;
  unsupported : string list;
      (** The names of its parts that this version does not know, which a later
          one wrote. Read, never written. *)
}

type error =
  [ `Remix of
    [ `Unreadable  (** Not a remix, or a damaged one. *)
    | `Too_large
    | `Newer  (** In a later format than this version knows. *)
    | `Invalid of string  (** The part of it that is wrong. *) ] ]

val error_to_string : error -> string

val of_string : string -> (t, [> error ]) result
(** A remix from its file's bytes. *)

val to_string : t -> (string, [> error ]) result
(** Its file's bytes, which {!of_string} reads back: an error for one that it
    would refuse. *)

val max_size : int
(** The bytes a file may have. *)
