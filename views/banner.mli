(** A title under its picture, its logo or its cover. *)

val make :
  ?background:string option Guitype.Reactive.accessor ->
  ?logo:string option Guitype.Reactive.accessor ->
  ?cover:string option Guitype.Reactive.accessor ->
  ?icon:Guitype.Icon.source option Guitype.Reactive.accessor ->
  children:string Guitype.Reactive.accessor list ->
  unit ->
  Guitype.View.t
