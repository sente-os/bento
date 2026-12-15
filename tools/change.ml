(* Tries Package_kit.change from a shell: change install|uninstall NAME...,
   printing its progress as it comes. *)

module Package_kit = Guitype_haiku.Package_kit

(* Prints the plan. With --plan, goes no further; with --only, goes on only
   with what was asked for, as Bento does with an uninstall. *)
let confirm ~mode ~names (plan : Package_kit.plan) =
  Printf.printf "plan: install [%s] uninstall [%s]\n%!"
    (String.concat " " plan.install)
    (String.concat " " plan.uninstall);
  match mode with
  | `Plan -> false
  | `Any -> true
  | `Only ->
      List.for_all
        (fun n -> List.exists (String.equal n) names)
        (plan.install @ plan.uninstall)

let print : Package_kit.progress -> unit = function
  | Downloading { package; fraction } ->
      Printf.printf "downloading %s %.0f%%\n%!" package (fraction *. 100.)
  | Applying -> print_endline "applying"

let () =
  match Array.to_list Sys.argv with
  | _ :: (("install" | "uninstall" | "update") as verb) :: rest -> (
      let mode, names =
        match rest with
        | "--plan" :: names -> (`Plan, names)
        | "--only" :: names -> (`Only, names)
        | names -> (`Any, names)
      in
      let kind : Package_kit.change =
        match verb with
        | "install" -> Install
        | "uninstall" -> Uninstall
        | _ -> Update
      in
      Eio_main.run @@ fun _ ->
      match
        Package_kit.change kind names ~confirm:(confirm ~mode ~names)
          ~on_progress:print
      with
      | Ok () -> print_endline "done"
      | Error `Declined ->
          prerr_endline "declined";
          exit 1
      | Error (`Package_kit _ as e) ->
          prerr_endline (Package_kit.error_to_string e);
          exit 1)
  | _ ->
      prerr_endline
        "usage: change install|uninstall|update [--plan|--only] NAME...";
      exit 2
