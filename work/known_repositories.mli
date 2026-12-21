(** The repositories a person has had, enabled or not, as Haiku's own
    Repositories preferences keep them, in its file: a repository disabled in
    one is there to be enabled in the other. Each is its name and its URL. *)

type error = Guitype_haiku.error

val read : string -> ((string * string) list, [> error ]) result
(** Those the file at this path names: none when there is no file yet. *)

val write : string -> (string * string) list -> (unit, [> error ]) result
(** [write path repositories] names these in the file instead, and keeps what
    else it holds. A file that is there and cannot be read is left as it is, an
    error. *)
