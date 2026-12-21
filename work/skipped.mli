(** The updates left unticked, each a package's name and the version it would
    bring, so that a newer one is ticked again. *)

type t

val of_text : string -> t
(** From the setting that keeps them: ["name=version"] between commas. What is
    no such pair is left out. *)

val to_text : t -> string
val mem : t -> name:string -> version:string -> bool

val set : t -> offered:Catalogue.entry list -> Catalogue.entry -> bool -> t
(** [set t ~offered entry skip] has the update of [entry] or not, as [skip]
    says, and none that is no longer [offered]. *)
