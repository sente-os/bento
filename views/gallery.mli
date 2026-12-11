(** Screenshots, each of which opens in a window of its own. *)

val make :
  title:string Guitype.Reactive.accessor ->
  files:string list Guitype.Reactive.accessor ->
  unit ->
  Guitype.View.t
