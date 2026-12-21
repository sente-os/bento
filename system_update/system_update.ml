module Version = Version

type error = [ `System_update of string ]

let error_to_string (`System_update message) = message

type system = {
  title : string;
  revision : string;
  versions : Version.t list;
  condition : Version.condition;
  paused : bool;
}

type package = {
  name : string;
  from : string option;
  to_ : string option;
  size : string;
}

type release = {
  id : string;
  title : string;
  revision : string;
  download : string;
  notes : string;
  packages : package list;
}

type found = Newest of { notes : string } | Newer of release

type progress = {
  doing : string option;
  fraction : float option;
  stoppable : bool;
}

external on_airos_raw : unit -> bool = "system_update_on_airos"
external cancel : unit -> unit = "system_update_cancel"
external progress_raw : unit -> string * float * bool = "system_update_progress"
external read_raw : unit -> Raw.system option = "system_update_read"
external check_raw : unit -> Raw.found = "system_update_check"
external install_raw : string -> Raw.outcome = "system_update_install"
external go_back_raw : string -> Raw.outcome = "system_update_go_back"
external retry_raw : unit -> Raw.outcome = "system_update_retry"
external keep_raw : unit -> Raw.outcome = "system_update_keep"
external discard_raw : unit -> Raw.outcome = "system_update_discard"
external restart_raw : unit -> Raw.outcome = "system_update_restart"
external settings_raw : unit -> bool * int = "system_update_settings"

external set_settings_raw : bool -> int -> Raw.outcome
  = "system_update_set_settings"

external boot_check_raw : unit -> Raw.outcome = "system_update_boot_check"
external daily_check_raw : unit -> Raw.outcome = "system_update_daily_check"

let on_airos = on_airos_raw ()
let some text = if String.equal text "" then None else Some text

let progress () =
  let doing, fraction, stoppable = progress_raw () in
  {
    doing = some doing;
    fraction = (if fraction >= 0. then Some fraction else None);
    stoppable;
  }

let read () =
  if not on_airos then None
  else
    Option.map
      (fun (s : Raw.system) ->
        {
          title = s.title;
          revision = s.revision;
          versions = Version.one_a_release s.versions;
          condition =
            Version.condition ~running_current:s.running_current
              ~restart_pending:s.restart_pending ~trial:s.trial
              ~last_boot:s.last_boot s.versions;
          paused = s.paused;
        })
      (Eio_unix.run_in_systhread read_raw)

(* A system thread runs to its end whatever becomes of its fiber, so it is
   told to end. *)
let stopped_with_fiber f =
  let result =
    Eio.Fiber.first
      (fun () -> Eio_unix.run_in_systhread f)
      (fun () -> Fun.protect ~finally:cancel Eio.Fiber.await_cancel)
  in
  Eio.Fiber.check ();
  result

let check () =
  match (stopped_with_fiber check_raw : Raw.found) with
  | Newest notes -> Ok (Newest { notes })
  | Unknown why -> Error (`System_update why)
  | Newer r ->
      let packages =
        List.map
          (fun (p : Raw.package) ->
            {
              name = p.name;
              from = some p.from;
              to_ = some p.to_;
              size = p.size;
            })
          r.packages
      in
      Ok
        (Newer
           {
             id = r.id;
             title = r.title;
             revision = r.revision;
             download = r.download;
             notes = r.notes;
             packages;
           })

let outcome : Raw.outcome -> _ = function
  | Done -> Ok ()
  | Cancelled -> Error `Cancelled
  | Failed why -> Error (`System_update why)

(* Nothing cancels these, so what would say so is a failure like any. *)
let uncancelled r : (unit, [> error ]) result =
  match outcome r with
  | Ok () -> Ok ()
  | Error `Cancelled -> Error (`System_update "it was stopped")
  | Error (`System_update _ as e) -> Error e

let to_end f = Eio.Cancel.protect (fun () -> Eio_unix.run_in_systhread f)
let install id = outcome (stopped_with_fiber (fun () -> install_raw id))

let go_back (v : Version.t) =
  uncancelled (to_end (fun () -> go_back_raw v.state))

let retry () = uncancelled (to_end retry_raw)
let keep_running () = uncancelled (to_end keep_raw)
let discard () = uncancelled (to_end discard_raw)
let restart () = uncancelled (to_end restart_raw)

type settings = { check_daily : bool; versions_to_keep : int }

(* Off air/OS there is no engine to ask: its defaults, which nothing uses. *)
let settings () =
  if not on_airos then { check_daily = false; versions_to_keep = 2 }
  else
    let check_daily, versions_to_keep = settings_raw () in
    { check_daily; versions_to_keep }

let set_settings s =
  uncancelled (set_settings_raw s.check_daily s.versions_to_keep)

let boot_check () = uncancelled (boot_check_raw ())
let daily_check () = uncancelled (daily_check_raw ())
