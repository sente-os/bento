module R = Guitype.Reactive
module Drawing = Guitype.Drawing
module Canvas = Guitype.Canvas

type sign = Install | Update | Uninstall
type progress = Ready | Turning of float | Filled of float

let is_ready = function Ready -> true | Turning _ | Filled _ -> false
let side = 1.6

let arc ({ x; y } : Drawing.point) ~radius ~start ~part : Drawing.path =
  let steps = Int.max 1 (Float.to_int (Float.ceil (part *. 48.))) in
  let at i : Drawing.point =
    let turn = start +. (part *. Float.of_int i /. Float.of_int steps) in
    let angle = turn *. 2. *. Float.pi in
    {
      x = x +. (radius *. Float.sin angle);
      y = y -. (radius *. Float.cos angle);
    }
  in
  List.init (steps + 1) (fun i : Drawing.step ->
      if i = 0 then Move_to (at i) else Line_to (at i))

let lines sign ~em (center : Drawing.point) : Drawing.path =
  let at (x, y) : Drawing.point =
    { x = center.x +. ((x -. 0.5) *. em); y = center.y +. ((y -. 0.5) *. em) }
  in
  let line : _ -> Drawing.path = function
    | [] -> []
    | first :: rest ->
        Move_to (at first) :: List.map (fun p -> Drawing.Line_to (at p)) rest
  in
  match sign with
  | Install ->
      line [ (0.5, 0.08); (0.5, 0.64) ]
      @ line [ (0.25, 0.41); (0.5, 0.66); (0.75, 0.41) ]
      @ line [ (0.12, 0.92); (0.88, 0.92) ]
  | Update ->
      arc center ~radius:(em *. 0.4) ~start:0.18 ~part:0.8
      @ line [ (0.64, 0.02); (0.5, 0.1); (0.64, 0.24) ]
  | Uninstall ->
      line [ (0.1, 0.22); (0.9, 0.22) ]
      @ line [ (0.36, 0.2); (0.36, 0.06); (0.64, 0.06); (0.64, 0.2) ]
      @ line [ (0.2, 0.24); (0.26, 0.94); (0.74, 0.94); (0.8, 0.24) ]

let draw ~sign ~progress ~hovered
    ({ width; height; em; read = _; seen = _ } : Drawing.size) =
  let center : Drawing.point = { x = width /. 2.; y = height /. 2. } in
  let ink part : Drawing.color = Faded (Document_text, part) in
  let pen = em /. 9. in
  let ring ~start ~part =
    let radius = em *. 0.46 in
    [
      Drawing.stroke (ink 0.15) ~width:(pen *. 1.5)
        (Drawing.circle center ~radius);
      Drawing.stroke Link ~width:(pen *. 1.5) (arc center ~radius ~start ~part);
    ]
  in
  let sign () =
    let color : Drawing.color =
      match (sign, hovered) with
      | (Install | Update), _ -> Link
      | Uninstall, true -> ink 0.8
      | Uninstall, false -> ink 0.35
    in
    (if hovered then
       [
         Drawing.fill (ink 0.1)
           (Drawing.circle center ~radius:(Float.min width height /. 2.));
       ]
     else [])
    @ [ Drawing.stroke color ~width:pen (lines sign ~em:(em *. 0.95) center) ]
  in
  (match progress with
    | Turning turn -> ring ~start:turn ~part:0.25
    | Filled value -> ring ~start:0. ~part:(Float.max 0. (Float.min 1. value))
    | Ready -> sign ())
  @ [ Drawing.area { left = 0.; top = 0.; right = width; bottom = height } () ]

let make ~sign ~tip ?(progress : progress R.accessor = Const Ready) ~on_click ()
    =
  R.untrack @@ fun () ->
  let hovered, set_hovered = R.create_signal ~equals:Bool.equal false in
  let pressed = ref false in
  Canvas.make ~width:(Const side)
    ~height:(Const (fun _size -> side))
    ~grows:(Const Canvas.Fixed)
    ~draw:
      (Derived
         (fun () ->
           draw ~sign:(R.get sign) ~progress:(R.get progress)
             ~hovered:(R.get hovered)))
    ~on_press:(fun () ->
      R.set set_hovered true;
      pressed := true)
    ~on_hover:(fun over -> R.set set_hovered (Option.is_some over))
    ~on_release:(fun () ->
      let act = !pressed && R.get hovered && is_ready (R.get progress) in
      pressed := false;
      if act then on_click ())
    ~tip:(fun () -> R.get tip)
    ()
