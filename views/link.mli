(** A text that leads out of Bento, underlined in the system's link colour. *)

val make :
  text:string Guitype.Reactive.fixed ->
  on_click:(unit -> unit) ->
  unit ->
  Guitype.View.t
(** [on_click] is called as a button's is: once the pointer is let go over it,
    or by Space or Enter while it has the keyboard, when its line is thicker.

    @raise Invalid_argument outside {!Guitype.App.run}. *)
