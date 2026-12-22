(** Screenshots, in lines that fill the width, as {!Lines.fill} lays them out.
    One that is pressed is shown large in a window without a border, with arrows
    to those beside it. The window closes on Escape, on a press anywhere outside
    it, and when its screenshot is no longer one of the [files]. *)

val make : files:string list Guitype.Reactive.accessor -> unit -> Guitype.View.t
