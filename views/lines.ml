module Drawing = Guitype.Drawing

(* A full line of pictures of one shape never needs more: it would have had
   room for another. *)
let most = 2.

let split ~width ~height ~gap ~shape pictures =
  let add (lines, line, taken) picture =
    let wide = shape picture *. height in
    let right = taken +. gap +. wide in
    if List.is_empty line then (lines, [ picture ], wide)
    else if Float.compare right width > 0 then
      (List.rev line :: lines, [ picture ], wide)
    else (lines, picture :: line, right)
  in
  let lines, line, _ = List.fold_left add ([], [], 0.) pictures in
  (List.rev lines, List.rev line)

let fill ~width ~height ~gap ~shape pictures =
  let place ~most top line =
    let gaps = gap *. Float.of_int (List.length line - 1) in
    let shapes = List.fold_left (fun sum p -> sum +. shape p) 0. line in
    let full = (width -. gaps) /. shapes in
    let high = Float.min most full in
    let bottom = top +. Float.round high in
    let _, frames =
      List.fold_left_map
        (fun left picture ->
          let right = left +. (shape picture *. high) in
          let frame : Drawing.rect =
            { left = Float.round left; top; right = Float.round right; bottom }
          in
          (right +. gap, (picture, frame)))
        0. line
    in
    (high, bottom +. gap, frames)
  in
  let most = most *. height in
  let full, last = split ~width ~height ~gap ~shape pictures in
  let (above, top), frames =
    List.fold_left_map
      (fun (_, top) line ->
        let high, top, frames = place ~most top line in
        ((high, top), frames))
      (most, 0.) full
  in
  let _, _, last = place ~most:above top last in
  List.concat frames @ last
