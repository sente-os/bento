module R = Guitype.Reactive
module App = Guitype.App
module Package_kit = Guitype_haiku.Package_kit
module C = Catalogue
module Names = Map.Make (String)

type repository_error =
  [ Package_kit.error
  | Known_repositories.error
  | `No_repository of string
  | `No_address of string ]

type asks = {
  go_on : text:string -> keep:string -> go:string -> grave:bool -> bool;
  unsettled : System.t -> unit;
  reopen : unit -> bool;
  repository_failed : repository_error -> unit;
}

type stage =
  | Waiting
  | Preparing
  | Checking
  | Downloading of { package : string; fraction : float }
  | Applying

type task = { change : Package_kit.change; stage : stage }
type failure = { attempted : Package_kit.change; why : string }
type look = Not_yet | Looked | Failed of string

type repository_work =
  | Idle
  | Looking
  | Adding
  | Enabling of C.repository
  | Disabling of C.repository
  | Deleting of C.repository

type size = Download of int | On_disk of int
type 'a signal = 'a R.accessor * 'a R.setter

type t = {
  computer : Computer.t;
  asks : asks;
  turns : Eio.Mutex.t;
  system : System.t;
  entries : C.entry list signal;
  offered : Package_kit.repository list signal;
  known : ((string * string) list, Known_repositories.error) result signal;
  apps : string Names.t signal;  (** The apps folder's files, by {!app_key}. *)
  store : Depot.t signal;
  screenshots : int signal;  (** How many were fetched. *)
  tasks : task Names.t signal;
  failures : failure Names.t signal;
  repository_work : repository_work signal;
  look : look signal;
  added_ours : bool R.accessor * (bool -> (unit, Guitype.Setting.error) result);
      (** Whether Sente's repository was added, or found there, once. *)
}

let get (value, _) = R.get value
let set (_, set) value = R.set set value
let update (_, set) f = R.update set f

(* A program's file is named as its package's app, but for case, which Haiku
   drops from a resolvable, and spaces. *)
let app_key name =
  String.lowercase_ascii (String.map (function ' ' -> '_' | c -> c) name)

let apps_of (computer : Computer.t) =
  Names.of_list
    (List.map (fun file -> (app_key file, file)) (computer.packages.apps ()))

let make (computer : Computer.t) ~repositories ~entries ~asks =
  let turns = Eio.Mutex.create () in
  {
    computer;
    asks;
    turns;
    system =
      System.make computer.system ~turns ~wait:(fun () ->
          computer.wait Mtime.Span.(100 * ms));
    entries = R.create_signal entries;
    offered = R.create_signal repositories;
    known = R.create_signal (Ok []);
    apps = R.create_signal (apps_of computer);
    store = R.create_signal (computer.packages.store repositories);
    screenshots = R.create_signal 0;
    tasks = R.create_signal Names.empty;
    failures = R.create_signal Names.empty;
    repository_work = R.create_signal Idle;
    look = R.create_signal Not_yet;
    added_ours = computer.flag "added sente's repository" ~default:false;
  }

let system t = t.system
let entries t = get t.entries

let find t name =
  List.find_opt
    (fun (e : C.entry) -> String.equal e.package.name name)
    (entries t)

let offered t = get t.offered
let task t name = Names.find_opt name (get t.tasks)
let tasks t = Names.bindings (get t.tasks)
let failure t name = Names.find_opt name (get t.failures)
let last_look t = get t.look
let repository_work t = get t.repository_work
let in_turn t f = Eio.Mutex.use_ro t.turns f

(* Read whole again after whatever changes it, in the same turn. *)
let reload t =
  Result.map
    (fun (repositories, entries) ->
      set t.apps (apps_of t.computer);
      set t.offered repositories;
      set t.store (t.computer.packages.store repositories);
      set t.entries entries)
    (t.computer.packages.load ())

let app t (e : C.entry) =
  if C.is_installed e then
    Option.bind (C.app_name e.package) (fun name ->
        Option.map
          (Filename.concat Computer.apps_folder)
          (Names.find_opt (app_key name) (get t.apps)))
  else None

let program t (e : C.entry) =
  if String.equal e.package.name C.own then None else app t e

let can_open t e = Option.is_some (program t e)

let open_app t e =
  Option.fold ~none:(Ok ()) ~some:t.computer.packages.start (program t e)

let can_donate (e : C.entry) =
  C.is_installed e && List.exists (String.equal "Sente") (C.makers e.package)

(* Written here alone, and never read from a package or a server: neither may
   say where money goes. *)
let donate t = t.computer.open_url "https://ko-fi.com/M2C42CU8AK"

let repository_of (e : C.entry) =
  match e.source with Repository name -> Some name | Local | Saved -> None

(* Where a repository's files are, when that is on this computer. *)
let folder_of t name =
  Option.bind
    (List.find_opt
       (fun (r : Package_kit.repository) -> String.equal r.name name)
       (offered t))
    (fun r -> Package_kit.local_folder r.base_url)

(* Those its repository carries, which are shown before a store's. *)
let carried t (e : C.entry) =
  match
    Option.map
      (fun folder -> C.pictures ~folder e.package.name)
      (Option.bind (repository_of e) (folder_of t))
  with
  | None
  | Some { icon = None; background = None; logo = None; screenshots = [] } ->
      None
  | Some _ as found -> found

let pictures t (e : C.entry) =
  ignore (get t.screenshots : int);
  match carried t e with
  | Some found -> found
  | None ->
      Depot.pictures (get t.store) ?repository:(repository_of e) e.package.name

let screenshots t (e : C.entry) =
  ignore (get t.screenshots : int);
  match carried t e with
  | Some found -> List.map Option.some found.screenshots
  | None ->
      Depot.screenshots (get t.store) ?repository:(repository_of e)
        e.package.name

let size t (e : C.entry) =
  match (e.source, e.status) with
  | Repository repository, (Available | Updatable _) ->
      Option.map
        (fun bytes -> Download bytes)
        (Depot.size (get t.store) ~repository ~version:e.package.version
           e.package.name)
  | Repository _, Installed { version } ->
      Option.map
        (fun bytes -> On_disk bytes)
        (t.computer.packages.file_size e.source { e.package with version })
  | (Local | Saved), (Available | Installed _ | Updatable _) ->
      Option.map
        (fun bytes -> On_disk bytes)
        (t.computer.packages.file_size e.source e.package)

let warn_of_store why = Logs.warn (fun f -> f "store data: %s" why)

let fetch_screenshots t (e : C.entry) =
  match
    R.untrack (fun () ->
        match carried t e with
        | Some _ -> []
        | None ->
            Depot.missing (get t.store) ?repository:(repository_of e)
              e.package.name)
  with
  | [] -> ()
  | missing ->
      App.fork (fun () ->
          List.iter
            (fun (url, file) ->
              match t.computer.packages.fetch ~url file with
              | Ok () -> update t.screenshots succ
              | Error why -> warn_of_store why)
            missing)

(* Everyday words for what went wrong: what it means where it is known,
   Package Kit's own words where it is not. *)
let why_not (change : Package_kit.change) names message =
  match C.missing message with
  | Some needed ->
      Printf.sprintf
        "%s cannot be %s: it needs %s, which none of your repositories offers."
        (Decision.and_list names)
        (match change with
        | Install -> "installed"
        | Update -> "updated"
        | Uninstall -> "uninstalled")
        needed
  | None ->
      Printf.sprintf "Could not %s %s. Package Kit says: %s"
        (match change with
        | Install -> "install"
        | Update -> "update"
        | Uninstall -> "uninstall")
        (Decision.and_list names) message

(* The checksums are fetched as packages are, under their own names. *)
let stage_of_progress : Package_kit.progress -> stage = function
  | Downloading { package; fraction } ->
      if String.ends_with ~suffix:".hpkg" package then
        Downloading { package; fraction }
      else Checking
  | Applying -> Applying

(* Whether a change goes on, asked of the person where it is theirs to say. *)
let confirm t ~ask ~refuse change names (plan : Package_kit.plan) =
  let is_local name = Option.is_some (folder_of t name) in
  let go_on () =
    let gone = C.to_save ~is_local (entries t) (Decision.removed plan) in
    match t.computer.packages.save gone with
    | Ok () -> true
    | Error e ->
        refuse
          (Printf.sprintf
             "Nothing was changed: Bento keeps a copy of what it uninstalls, \
              and could not, as %s."
             (Saved.error_to_string e));
        false
  in
  match
    Decision.make ~on_airos:(System.on_airos t.system) ~ask change names plan
  with
  | Go -> go_on ()
  | Refuse why ->
      refuse why;
      false
  | Ask { text; keep; go; grave } ->
      t.asks.go_on ~text ~keep ~go ~grave && go_on ()

let own_version t =
  Option.bind (find t C.own) (fun (e : C.entry) ->
      match e.status with
      | Installed { version } | Updatable { installed = version } ->
          Some version
      | Available -> None)

(* Bento, replaced, is the old one until it is opened again. Asked once what
   was chosen with it is done, and not when air/OS waits for a restart, which
   opens the new one anyway; nothing is cut off by reopening. *)
let offer_reopen t =
  App.fork (fun () ->
      in_turn t ignore;
      if (not (System.unsettled t.system)) && t.asks.reopen () then
        in_turn t t.computer.reopen)

(* What was asked for, once its turn has come. *)
let make_change t ~ask ~set_stage ~refuse change names =
  let before = own_version t in
  set_stage
    (match (change : Package_kit.change) with
    | Install | Update -> Checking
    | Uninstall -> Preparing);
  match
    t.computer.packages.change change names
      ~confirm:(confirm t ~ask ~refuse change names) ~on_progress:(fun p ->
        set_stage (stage_of_progress p))
  with
  | Error `Declined -> ()
  | Error (`Package_kit message) -> refuse (why_not change names message)
  | Ok () ->
      Result.iter_error
        (fun e -> refuse (Package_kit.error_to_string e))
        (reload t);
      if not (Option.equal String.equal before (own_version t)) then
        offer_reopen t

let request ?(ask = false) t change names =
  let each f = List.iter f names in
  let set_stage stage =
    each (fun name -> update t.tasks (Names.add name { change; stage }))
  in
  let refuse why =
    each (fun name ->
        update t.failures (Names.add name { attempted = change; why }))
  in
  let settled f =
    if System.unsettled t.system then
      App.fork (fun () -> t.asks.unsettled t.system)
    else f ()
  in
  App.fork (fun () ->
      settled (fun () ->
          each (fun name -> update t.failures (Names.remove name));
          set_stage Waiting;
          in_turn t (fun () ->
              (* air/OS may have been changed while this waited. *)
              settled (fun () ->
                  make_change t ~ask ~set_stage ~refuse change names);
              each (fun name -> update t.tasks (Names.remove name)))))

(* A server's name is now and then not found, and is the next time. *)
let tries = 4

let rec refresh ?(tries = tries) t (r : Package_kit.repository) =
  match t.computer.packages.refresh r.name with
  | Ok () -> None
  | Error _ when tries > 1 ->
      t.computer.wait Mtime.Span.(1 * s);
      refresh ~tries:(tries - 1) t r
  | Error e ->
      Some
        (Printf.sprintf
           "Could not reach %s, so what it offers may be newer than shown. %s"
           r.name
           (Package_kit.error_to_string e))

(* The system keeps one repository of a name, and Sente's is named so by its
   store. *)
let is_ours name = String.equal name "Sente"

let added_ours t =
  Result.iter_error
    (fun e ->
      Logs.warn (fun f ->
          f "Sente's repository may be added again: %s"
            (Guitype.Setting.error_to_string e)))
    (snd t.added_ours true)

let rec add_ours ?(tries = tries) t =
  match
    in_turn t (fun () ->
        Result.map
          (fun (_name : string) ->
            added_ours t;
            Result.iter_error
              (fun e ->
                Logs.warn (fun f ->
                    f "what Sente's repository offers was not read: %s"
                      (Package_kit.error_to_string e)))
              (reload t))
          (t.computer.packages.add_repository t.computer.packages.our_repository))
  with
  | Ok () -> ()
  | Error _ when tries > 1 ->
      t.computer.wait Mtime.Span.(1 * s);
      add_ours ~tries:(tries - 1) t
  | Error e ->
      Logs.warn (fun f ->
          f "Sente's repository was not added: %s"
            (Package_kit.error_to_string e))

(* Once, so that whoever takes it away is not given it again. *)
let bring_ours t =
  if not (R.untrack (fun () -> R.get (fst t.added_ours))) then
    match t.computer.packages.known_repositories () with
    | Error e ->
        Logs.warn (fun f ->
            f "Sente's repository was not added: %s"
              (Guitype_haiku.error_to_string e))
    | Ok known ->
        if
          List.exists (fun (name, _url) -> is_ours name) known
          || List.exists
               (fun (r : Package_kit.repository) -> is_ours r.name)
               (R.untrack (fun () -> offered t))
        then added_ours t
        else add_ours t

let look_for_updates t =
  System.look t.system;
  set t.repository_work Looking;
  App.fork (fun () ->
      bring_ours t;
      (* Each is asked, though one before it did not answer. *)
      let unreached = List.filter_map (refresh t) (offered t) in
      (* What a store shows is no reason to stop: a page goes without. *)
      List.iter warn_of_store (t.computer.packages.fetch_store (offered t));
      let reloaded =
        in_turn t (fun () ->
            let reloaded = reload t in
            set t.repository_work Idle;
            reloaded)
      in
      set t.look
        (match (reloaded, unreached) with
        | Error e, _ -> Failed (Package_kit.error_to_string e)
        | Ok (), why :: _ -> Failed why
        | Ok (), [] -> Looked))

let repositories t =
  C.repositories
    ~known:(Result.value (get t.known) ~default:[])
    ~enabled:
      (List.map
         (fun (r : Package_kit.repository) -> (r.name, r.base_url))
         (offered t))

let unread_repositories t =
  match get t.known with Ok _ -> None | Error e -> Some e

let read_repositories t =
  set t.known (t.computer.packages.known_repositories ())

let ( let* ) = Result.bind

(* A failure is told once the turn is over, so its alert holds up no change. *)
let change_repositories t work f =
  set t.repository_work work;
  App.fork (fun () ->
      let result =
        in_turn t (fun () ->
            let result : (unit, repository_error) result =
              let* () = f () in
              (reload t :> (unit, repository_error) result)
            in
            set t.repository_work Idle;
            result)
      in
      Result.iter_error t.asks.repository_failed result)

(* Package Kit says no more than "Invalid Argument" of an address that leads to
   no repository. *)
let add t url =
  match t.computer.packages.add_repository url with
  | Ok (_name : string) -> Ok ()
  | Error (`Package_kit message)
    when String.ends_with ~suffix:"Invalid Argument" message ->
      Error (`No_repository url)
  | Error (`Package_kit _ as e) -> Error e

let add_repository t url ~on_added =
  if
    List.exists
      (fun scheme -> String.starts_with ~prefix:scheme url)
      [ "https://"; "http://"; "file://" ]
  then change_repositories t Adding (fun () -> Result.map on_added (add t url))
  else App.fork (fun () -> t.asks.repository_failed (`No_address url))

let enable t (r : C.repository) =
  change_repositories t (Enabling r) (fun () -> add t r.url)

let remove t (r : C.repository) =
  (t.computer.packages.remove_repository r.name
    :> (unit, repository_error) result)

(* Keeps [also] and those known, but for [r]. *)
let keep t ~also (r : C.repository) =
  let kept =
    let* known = get t.known in
    let known =
      also @ List.filter (fun (_, url) -> not (String.equal url r.url)) known
    in
    let* () = t.computer.packages.keep_repositories known in
    Ok (set t.known (Ok known))
  in
  (kept :> (unit, repository_error) result)

let disable t (r : C.repository) =
  change_repositories t (Disabling r) (fun () ->
      let* () = keep t ~also:[ (r.name, r.url) ] r in
      remove t r)

let delete t (r : C.repository) =
  change_repositories t (Deleting r) (fun () ->
      let* () = keep t ~also:[] r in
      if r.enabled then remove t r else Ok ())
