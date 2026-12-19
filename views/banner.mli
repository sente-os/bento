(** A title over its picture, beside its logo, cover or icon. The picture is
    1920 by 480, and the banner keeps that shape at any width. *)

val make :
  ?background:string option Guitype.Reactive.accessor ->
  ?logo:string option Guitype.Reactive.accessor ->
  ?cover:string option Guitype.Reactive.accessor ->
  ?icon:Guitype.Icon.source option Guitype.Reactive.accessor ->
  children:string Guitype.Reactive.accessor list ->
  unit ->
  Guitype.View.t
