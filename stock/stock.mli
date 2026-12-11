(** What air/OS came with, as it records it itself. *)

val packages : release:string -> records:string -> string list option
(** The names of the packages of the release installed, uninstalled since or
    not: [release] is the file that names it, [records] the folder of those
    installed. None where it is not known. *)
