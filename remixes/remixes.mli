(** The remixes opened on this computer, each kept in a folder, with what it
    changed here, so that it can be undone. *)

type error = [ `Remixes of string ]

val error_to_string : error -> string

type changed = { installed : string list; uninstalled : string list }
(** Packages a remix put in and took away, with what went along. *)

val unchanged : changed
val is_unchanged : changed -> bool

val add : folder:string -> string -> (Remix.t, [> error ]) result
(** [add ~folder file] reads the remix in [file], and keeps it in place of
    another revision of it. *)

val keep : folder:string -> Remix.t -> (unit, [> error ]) result
(** Keeps one made here, in place of another revision of it. *)

val save : string -> Remix.t -> (unit, [> error ]) result
(** [save path remix] writes its file, to be given away. *)

val all : folder:string -> Remix.t list
(** Those kept, in order of name. *)

val delete : folder:string -> Remix.t -> (unit, [> error ]) result

val is_mine : folder:string -> Remix.t -> bool
(** Whether it was made on this computer, not read from a file. *)

val preview : folder:string -> Remix.t -> string option
(** The file of a kept remix's preview. *)

val icon : folder:string -> Remix.t -> string option
(** The file of a kept remix's icon, which another icon has another of. *)

val changed : folder:string -> Remix.t -> (changed, [> error ]) result
(** What it has changed and is not undone yet. *)

val set_changed :
  folder:string -> Remix.t -> changed -> (unit, [> error ]) result
