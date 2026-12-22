(** Pictures side by side, on as many lines as they need. *)

val fill :
  width:float ->
  height:float ->
  gap:float ->
  shape:('a -> float) ->
  'a list ->
  ('a * Guitype.Drawing.rect) list
(** Each picture and where it is shown, in their order, [shape] being how wide
    one is for its height. A line takes as many as fit in [width] at [height],
    [gap] apart, and is then made larger, its pictures keeping their shapes,
    until it fills [width]: up to twice [height], so that a picture alone does
    not take the page. The last line is no higher than the one above it, so
    pictures of one shape stand in columns. One wider than [width] is made
    smaller. *)
