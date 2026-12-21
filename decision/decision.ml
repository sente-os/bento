module P = Guitype_haiku.Package_kit

type t =
  | Go
  | Refuse of string
  | Ask of { text : string; keep : string; go : string; grave : bool }

let keeps = [ "bento"; "haiku"; "haiku_loader" ]

(* On air/OS, only an update of it replaces these, the two together. On Haiku
   they are packages like any. *)
let system = [ "haiku"; "haiku_loader" ]
let can_uninstall name = not (List.mem name keeps)

let can (change : P.change) (e : Catalogue.entry) =
  match (change, e.status) with
  | Install, Available | Update, Updatable _ -> true
  | Uninstall, (Installed _ | Updatable _) -> can_uninstall e.package.name
  | Install, (Installed _ | Updatable _)
  | Update, (Installed _ | Available)
  | Uninstall, Available ->
      false

let and_list names =
  match List.rev names with
  | [] -> ""
  | [ last ] -> last
  | last :: rest -> String.concat ", " (List.rev rest) ^ " and " ^ last

let without names = List.filter (fun name -> not (List.mem name names))
let within names = List.filter (fun name -> List.mem name names)
let removed (plan : P.plan) = without plan.install plan.uninstall

let make ~on_airos ~ask (change : P.change) names plan =
  let asked = and_list names in
  let gone = removed plan in
  let verb =
    match change with
    | Install -> "installed"
    | Uninstall -> "uninstalled"
    | Update -> "updated"
  in
  match
    ( within keeps gone,
      List.filter
        (fun name ->
          on_airos
          && (List.mem name plan.uninstall || List.mem name plan.install))
        system )
  with
  | kept :: _, _ ->
      Refuse
        (if List.mem kept names then
           Printf.sprintf "%s cannot be uninstalled: the system needs it." kept
         else
           Printf.sprintf "%s cannot be %s: that would uninstall %s." asked verb
             kept)
  | [], (_ :: _ as replaced) ->
      Refuse
        (Printf.sprintf
           "%s cannot be %s: that would replace %s, which only an update of \
            the system does."
           asked verb (and_list replaced))
  | [], [] -> (
      match (change, without names gone) with
      | (Install | Update), [] -> Go
      | (Install | Update), others ->
          Ask
            {
              text =
                Printf.sprintf "For %s to be %s, %s must be uninstalled." asked
                  verb (and_list others);
              keep = "Cancel";
              go = "Uninstall";
              grave = true;
            }
      | Uninstall, [] ->
          if ask then
            Ask
              {
                text = Printf.sprintf "Uninstall %s?" asked;
                keep = "Cancel";
                go = "Uninstall";
                grave = false;
              }
          else Go
      | Uninstall, others ->
          let need, them, go =
            match others with
            | [ other ] -> ("needs", other, "Uninstall both")
            | _ ->
                ( "need",
                  "them",
                  Printf.sprintf "Uninstall all %d" (List.length gone) )
          in
          Ask
            {
              text =
                Printf.sprintf "%s %s %s, so uninstalling %s uninstalls %s too."
                  (and_list others) need asked asked them;
              keep = "Keep " ^ asked;
              go;
              grave = true;
            })
