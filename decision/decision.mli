(** Whether a change of packages goes on, once Package Kit has worked out all it
    takes along. *)

module Package_kit := Guitype_haiku.Package_kit

type t =
  | Go
  | Refuse of string  (** Why, for a person. *)
  | Ask of { text : string; keep : string; go : string; grave : bool }
      (** A question, its button that changes nothing and the one that goes on;
          [grave] when more goes than was asked for. *)

val can_uninstall : string -> bool
(** Whether the package of this name may go: not air/OS's core, without which
    the computer does not start, nor Bento, which brings the rest back. What
    these need in turn is Package Kit's to find. *)

val can : Package_kit.change -> Catalogue.entry -> bool
(** Whether an entry offers the change: what is not installed can be, what a
    repository has newer can be updated, and what is installed can go if it
    {!can_uninstall}. *)

val removed : Package_kit.plan -> string list
(** What a plan takes away for good: not what it replaces with another version.
*)

val make :
  on_airos:bool ->
  ask:bool ->
  Package_kit.change ->
  string list ->
  Package_kit.plan ->
  t
(** [make ~on_airos ~ask change names plan] is for the [change] asked for of
    [names]. On air/OS the system is replaced whole, never by a package's
    change; on Haiku it is packages, updated as any. To [ask] is for an
    uninstall a slip of the mouse could start. *)

val and_list : string list -> string
(** ["a"], ["a and b"], ["a, b and c"]. *)
