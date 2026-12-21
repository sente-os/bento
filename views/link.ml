module R = Guitype.Reactive
module Drawing = Guitype.Drawing
module Canvas = Guitype.Canvas

let draw ~text ~hovered ~focused
    ({ width; height; em; read = _; seen = _ } : Drawing.size) =
  let font = Drawing.font_height ~size:em () in
  let color : Drawing.color =
    if hovered then Mixed (Link, Document_text, 0.4) else Link
  in
  let line = Float.max 1. (Float.round (em /. 12.)) in
  let under = Float.round font.ascent +. line in
  [
    (* On the line a label of the same height has its text on. *)
    Drawing.text color ~size:em
      { x = 0.; y = font.ascent -. (font.capitals /. 2.) }
      text;
    Drawing.fill color
      (Drawing.rounded
         {
           left = 0.;
           top = under;
           right = width;
           bottom = (under +. if focused then 2. *. line else line);
         });
    Drawing.area { left = 0.; top = 0.; right = width; bottom = height } ();
  ]

let make ~text ~on_click () =
  R.untrack @@ fun () ->
  let text = R.fixed text in
  let hovered, set_hovered = R.create_signal ~equals:Bool.equal false in
  let focused, set_focused = R.create_signal ~equals:Bool.equal false in
  let pressed = ref false in
  Canvas.make
    ~width:
      (Derived
         (fun () ->
           let em = Drawing.font_size () in
           Drawing.text_width ~size:em text /. em))
    ~height:
      (Const
         (fun { em; _ } ->
           let font = Drawing.font_height ~size:em () in
           (font.ascent +. font.descent) /. em))
    ~grows:(Const Canvas.Fixed)
    ~draw:
      (Derived
         (fun () ->
           draw ~text ~hovered:(R.get hovered) ~focused:(R.get focused)))
    ~on_press:(fun () ->
      R.set set_hovered true;
      pressed := true)
    ~on_hover:(fun over -> R.set set_hovered (Option.is_some over))
    ~on_release:(fun () ->
      let act = !pressed && R.get hovered in
      pressed := false;
      if act then on_click ())
    ~on_key:(function
      | Enter | Char ' ' -> on_click ()
      | Left | Right | Up | Down | Page_up | Page_down | Home | End | Escape
      | Backspace | Delete | Char _ | Command _ ->
          ())
    ~on_focus:(R.set set_focused) ()
