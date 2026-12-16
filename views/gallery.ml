module Color = Guitype.Color
module R = Guitype.Reactive
module Drawing = Guitype.Drawing
module Canvas = Guitype.Canvas
module View = Guitype.View
module Window = Guitype.Window
module Key = Guitype.Key

let black = Drawing.Rgb Color.black

let frames files ({ width; em; read; _ } : Drawing.size) =
  let height = Float.round (em *. 9.) and gap = Float.round (em *. 0.5) in
  let place (left, top) (i, (picture : Drawing.picture)) =
    let wide = Float.round (picture.width *. height /. picture.height) in
    let left, top =
      if left > 0. && left +. wide > width then (0., top +. height +. gap)
      else (left, top)
    in
    let frame : Drawing.rect =
      { left; top; right = left +. wide; bottom = top +. height }
    in
    ((left +. wide +. gap, top), (i, picture, frame))
  in
  (* Twice as high as its frame, which is in points: a screen at 200% has two
     pixels to each. *)
  List.mapi
    (fun i file ->
      Option.map
        (fun picture -> (i, picture))
        (read ~height:(height *. 2.) file))
    files
  |> List.filter_map Fun.id
  |> List.fold_left_map place (0., 0.)
  |> snd

let bottom frames =
  List.fold_left
    (fun most (_, _, ({ bottom; _ } : Drawing.rect)) -> Float.max most bottom)
    0. frames

let large ~title ~files ~first ~close =
  let place, set_place = R.create_signal ~equals:Int.equal first in
  let count () = List.length (R.get files) in
  let turn by =
    let next = R.get place + by in
    if next >= 0 && next < count () then R.set set_place next
  in
  let draw ({ width; height; read; _ } : Drawing.size) =
    let whole : Drawing.rect =
      { left = 0.; top = 0.; right = width; bottom = height }
    in
    let picture =
      Option.bind
        (List.nth_opt (R.get files) (R.get place))
        (fun file -> read file)
    in
    Drawing.fill black (Drawing.rounded whole)
    :: Option.fold picture ~none:[] ~some:(fun picture ->
        [ Drawing.picture picture (Drawing.fitted picture whole) ])
  in
  let view =
    Canvas.make ~width:(Const 20.)
      ~height:(Const (fun _ -> 15.))
      ~grows:(Const Both) ~draw:(Const draw)
      ~on_key:(function
        | Left -> turn (-1)
        | Right | Char ' ' -> turn 1
        | Up | Down | Page_up | Page_down | Home | End | Enter | Escape
        | Backspace | Delete | Char _ | Command _ ->
            ())
      ()
  in
  Window.make
    ~size:(Const (70., 40.))
    ~margin:(Const No_spacing)
    ~shortcuts:(Const [ (Key.Escape, close) ])
    ~title:
      (Derived
         (fun () ->
           Printf.sprintf "%s: screenshot %d of %d" (R.get title)
             (R.get place + 1)
             (count ())))
    ~on_close:close ~children:[ Const view ] ();
  View.focus view

let make ~title ~files () =
  R.untrack @@ fun () ->
  let opened, set_opened = R.create_signal None in
  Window.while_
    (Derived (fun () -> Option.is_some (R.get opened)))
    (fun () ->
      Option.iter
        (fun first ->
          large ~title ~files ~first ~close:(fun () -> R.set set_opened None))
        (R.get opened));
  let draw size =
    List.concat_map
      (fun (i, picture, frame) ->
        [ Drawing.picture picture frame; Drawing.area frame i ])
      (frames (R.get files) size)
  in
  Canvas.make ~width:(Const 10.)
    ~height:(Const (fun size -> bottom (frames (R.get files) size) /. size.em))
    ~draw:(Const draw)
    ~on_press:(fun i -> R.set set_opened (Some i))
    ()
