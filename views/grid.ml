module Drawing = Guitype.Drawing

let frames ~width ~least ~gap ~shape count =
  let fit = Int.of_float ((width +. gap) /. (least +. gap)) in
  let columns = Int.max 1 (Int.min fit count) in
  let gaps = gap *. Float.of_int (columns - 1) in
  let wide =
    Float.min (2. *. least) ((width -. gaps) /. Float.of_int columns)
  in
  let high = Float.round (wide /. shape) in
  List.init count (fun i ->
      let left = Float.of_int (i mod columns) *. (wide +. gap) in
      let top = Float.of_int (i / columns) *. (high +. gap) in
      let frame : Drawing.rect =
        {
          left = Float.round left;
          top;
          right = Float.round (left +. wide);
          bottom = top +. high;
        }
      in
      frame)
