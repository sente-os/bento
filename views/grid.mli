(** Frames of one size, in columns that fill a width. *)

val frames :
  width:float ->
  least:float ->
  gap:float ->
  shape:float ->
  int ->
  Guitype.Drawing.rect list
(** That many frames, [gap] apart, each [shape] times as wide as it is high, in
    as many columns as fit in [width] at [least] wide, or one for each if there
    are fewer. They are as wide as fills [width], up to twice [least], so that
    one alone does not take the page; where not even one fits, it is as wide as
    [width]. *)
