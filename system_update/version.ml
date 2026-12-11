(* system_update_stubs.cpp builds [t]: its fields in order. *)
type t = {
  state : string;
  title : string;
  revision : string;
  installed : string;
  release : string;
  current : bool;
  running : bool;
  bootable : bool;
  failed : bool;
}

let one_a_release versions =
  let seen, shown =
    List.fold_left
      (fun (seen, shown) v ->
        if List.mem v.release seen && not v.running then (seen, shown)
        else (v.release :: seen, v :: shown))
      ([], []) versions
  in
  ignore (seen : string list);
  List.rev shown

type condition = Current | Restart_needed | Did_not_start | Cut_short | Older

let condition ~running_current ~restart_pending ~trial ~last_boot versions =
  if running_current then if restart_pending then Restart_needed else Current
  else
    let current = List.find_opt (fun v -> v.current) versions in
    let running = List.find_opt (fun v -> v.running) versions in
    match (current, running) with
    | Some c, Some r
      when (not trial) && c.bootable && String.equal c.release r.release ->
        Restart_needed
    | Some { bootable = false; _ }, _ -> Cut_short
    | (Some _ | None), _ -> (
        match last_boot with
        | "fallback" -> Did_not_start
        | "recovery" -> Cut_short
        | _ -> Older)
