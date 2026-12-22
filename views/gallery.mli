(** Screenshots, in frames of one size that fill the width, as {!Grid.frames}
    has them, with a frame kept after them for each of those [awaited], none
    unless given: where one is shown does not change as others arrive. One that
    is pressed is shown large in a window without a border, with arrows to those
    beside it. The window closes on Escape, on a press anywhere outside it, and
    when its screenshot is no longer one of the [files]. *)

val make :
  files:string list Guitype.Reactive.accessor ->
  ?awaited:int Guitype.Reactive.accessor ->
  unit ->
  Guitype.View.t
