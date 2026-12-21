module R = Guitype.Reactive
module App = Guitype.App
module S = System_update
module V = S.Version

type look =
  | Not_yet
  | Looking
  | Newest of { notes : string }
  | Newer of S.release
  | Failed of string

type change =
  | Restarting
  | Removing_update
  | Repairing
  | Keeping_version
  | Going_back
  | Discarding

type work = Idle | Waiting | Installing of S.progress | Changing of change
type 'a signal = 'a R.accessor * 'a R.setter

type t = {
  computer : Computer.system;
  turns : Eio.Mutex.t;
  wait : unit -> unit;
  system : S.system option signal;
  look : look signal;
  work : work signal;
  problem : string option signal;
  fetched : float option signal;
  settings : S.settings signal;
}

let get (value, _) = R.get value
let set (_, set) value = R.set set value
let reload t = set t.system (t.computer.read ())

let make (computer : Computer.system) ~turns ~wait =
  let t =
    {
      computer;
      turns;
      wait;
      system = R.create_signal None;
      look = R.create_signal Not_yet;
      work = R.create_signal Idle;
      problem = R.create_signal None;
      fetched = R.create_signal None;
      settings = R.create_signal (computer.settings ());
    }
  in
  App.fork (fun () -> reload t);
  t

let on_airos t = t.computer.on_airos
let system t = get t.system
let condition t = Option.map (fun (s : S.system) -> s.condition) (system t)
let last_look t = get t.look
let work t = get t.work
let fetched t = get t.fetched
let problem t = get t.problem
let settings t = get t.settings

let is_idle t =
  match work t with
  | Idle -> true
  | Waiting | Installing _ | Changing _ -> false

let looking t =
  match last_look t with
  | Looking -> true
  | Not_yet | Newest _ | Newer _ | Failed _ -> false

let newer t =
  match (last_look t, condition t) with
  | Newer r, Some V.Current -> Some r
  | Newer _, (Some (Restart_needed | Did_not_start | Cut_short | Older) | None)
    ->
      None
  | (Not_yet | Looking | Newest _ | Failed _), _ -> None

let unsettled t =
  match condition t with
  | Some (V.Restart_needed | Did_not_start | Cut_short | Older) -> true
  | Some Current | None -> false

let pending t = Option.is_some (newer t) || unsettled t || not (is_idle t)

let paused t =
  Option.is_some (newer t)
  && Option.fold ~none:false ~some:(fun (s : S.system) -> s.paused) (system t)

let look t =
  if t.computer.on_airos && is_idle t && not (looking t) then begin
    set t.look Looking;
    App.fork (fun () ->
        set t.look
          (match t.computer.check () with
          | Ok (Newest { notes }) -> Newest { notes }
          | Ok (Newer r) -> Newer r
          | Error e -> Failed (S.error_to_string e)))
  end

let in_turn t first f =
  set t.problem None;
  set t.work first;
  App.fork (fun () ->
      (* Read again before its turn is over: what has waited for it looks. *)
      let result =
        Eio.Mutex.use_ro t.turns (fun () ->
            let result = f () in
            reload t;
            result)
      in
      set t.work Idle;
      Result.iter_error
        (fun e -> set t.problem (Some (S.error_to_string e)))
        result)

(* The engine tells of the work before this until it has begun, so not at
   once. *)
let rec follow t =
  t.wait ();
  let now = t.computer.progress () in
  Option.iter (fun part -> set t.fetched (Some part)) now.fraction;
  set t.work (Installing { now with fraction = fetched t });
  follow t

let install t (r : S.release) =
  in_turn t Waiting (fun () ->
      set t.work
        (Installing { doing = None; fraction = fetched t; stoppable = false });
      match
        Eio.Fiber.first (fun () -> t.computer.install r.id) (fun () -> follow t)
      with
      | Ok () ->
          set t.fetched None;
          set t.look (Newest { notes = r.notes });
          Ok ()
      | Error `Cancelled -> Ok ()
      | Error (`System_update _ as e) -> Error e)

let pause t = t.computer.cancel ()

let discard t =
  in_turn t (Changing Discarding) (fun () ->
      Result.map (fun () -> set t.fetched None) (t.computer.discard ()))

let restart t = in_turn t (Changing Restarting) t.computer.restart

let retry t =
  in_turn t (Changing Restarting) (fun () ->
      Result.bind (t.computer.retry ()) t.computer.restart)

let keep_running t mending =
  in_turn t
    (Changing
       (match mending with
       | `Removing_update -> Removing_update
       | `Repairing -> Repairing
       | `Keeping_version -> Keeping_version))
    t.computer.keep_running

let go_back t version =
  in_turn t (Changing Going_back) (fun () ->
      Result.map (fun () -> set t.look Not_yet) (t.computer.go_back version))

let set_settings t settings =
  match t.computer.set_settings settings with
  | Ok () -> set t.settings settings
  | Error e -> set t.problem (Some (S.error_to_string e))
