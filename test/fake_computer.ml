(* A computer that is not there, whose packages and system are what a test says,
   and which notes what is done to it. *)

module R = Guitype.Reactive
module P = Guitype_haiku.Package_kit
module S = System_update
module C = Catalogue

let package ?(version = "1-1") name : P.package =
  {
    name;
    version;
    summary = name ^ " itself";
    description = "";
    urls = [];
    provides = [ "cmd:" ^ name ];
    copyrights = [];
    licenses = [];
  }

type computer = {
  mutable offered : P.package list;
  mutable installed : P.package list;
  mutable saved : P.package list;
  mutable plan : P.change -> string list -> P.plan;
  mutable save_fails : string option;
  mutable change_fails : string option;
  mutable fetches : (P.progress -> unit) -> unit;  (** Before a change. *)
  mutable system : S.system option;
  mutable on_airos : bool;
  mutable found : (S.found, S.error) result;
  mutable install : unit -> (unit, [ S.error | `Cancelled ]) result;
  mutable done_ : string list;  (** What was done, newest first. *)
  mutable skipped : string;  (** As the setting keeps it. *)
  mutable skipped_system : string;  (** As its setting keeps it. *)
  mutable fraction : float option;  (** Of air/OS's update. *)
  mutable stoppable : bool;  (** Whether air/OS's update still stops. *)
  mutable adds : unit -> unit;  (** Until a repository is added. *)
  mutable add_fails : string option;  (** Package Kit's word for it. *)
  mutable refresh : unit -> unit;  (** Until a repository has answered. *)
  mutable fetch_store : unit -> unit;  (** Until the stores have. *)
  mutable apps : string list;  (** The files of the apps folder. *)
  mutable enabled : (string * string) list;  (** Its repositories. *)
  mutable known : ((string * string) list, string) result;
  mutable added_ours : bool;  (** As the setting keeps it. *)
}

let verb : P.change -> string = function
  | Install -> "install"
  | Uninstall -> "uninstall"
  | Update -> "update"

let simple : P.change -> string list -> P.plan =
 fun change names ->
  match change with
  | Install -> { install = names; uninstall = [] }
  | Uninstall -> { install = []; uninstall = names }
  | Update -> { install = names; uninstall = names }

let computer () =
  {
    offered = [];
    installed = [ package "nano"; package "wifi"; package "haiku" ];
    saved = [];
    plan = simple;
    save_fails = None;
    change_fails = None;
    fetches = (fun _on_progress -> ());
    on_airos = true;
    system = None;
    found = Ok (Newest { notes = "" });
    install = (fun () -> Ok ());
    done_ = [];
    skipped = "";
    skipped_system = "";
    stoppable = true;
    fraction = Some 0.5;
    adds = ignore;
    add_fails = None;
    refresh = ignore;
    fetch_store = ignore;
    apps = [];
    enabled = [ ("far", "https://example.org") ];
    known = Ok [];
    added_ours = true;
  }

let ours = "https://pkg.getsente.io/Sente"
let note c what = c.done_ <- what :: c.done_
let named names (p : P.package) = List.mem p.name names

(* Package Kit's part: the plan asked about, and then carried out. *)
let change c change names ~confirm ~on_progress =
  let plan = c.plan change names in
  if not (confirm plan) then Error `Declined
  else begin
    c.fetches on_progress;
    on_progress P.Applying;
    match c.change_fails with
    | Some why -> Error (`Package_kit why)
    | None ->
        note c (verb change ^ " " ^ String.concat " " names);
        let known = c.offered @ c.saved in
        c.installed <-
          List.filter (named plan.install) known
          @ List.filter
              (Fun.negate (named (plan.install @ plan.uninstall)))
              c.installed;
        Ok ()
  end

let save c names =
  match c.save_fails with
  | Some why -> Error (`Saved why)
  | None ->
      List.iter (fun name -> note c ("save " ^ name)) names;
      c.saved <- List.filter (named names) c.installed @ c.saved;
      Ok ()

(* Filed as a store would file them. *)
let load c () =
  let repositories : P.repository list =
    List.mapi
      (fun i (name, base_url) : P.repository ->
        {
          name;
          base_url;
          identifier = name;
          packages = (if i = 0 then c.offered else []);
        })
      c.enabled
  in
  Ok
    ( repositories,
      C.make
        ~listing:(fun ?repository:_ name ->
          {
            C.unlisted with
            categories =
              (match name with
              | "git" -> [ C.Development ]
              | "airos_lame" -> [ C.Audio ]
              | _ -> []);
          })
        ~compare:String.compare ~repositories ~installed:c.installed
        ~saved:c.saved )

let does c what () =
  note c what;
  Ok ()

let does_reopen c () = note c "reopen"

let make c ~wait : Work.Computer.t =
  {
    packages =
      {
        load = load c;
        change = change c;
        save = save c;
        file_size =
          (fun _source p ->
            if String.equal p.name "nano" then Some 286564 else None);
        refresh =
          (fun _name ->
            c.refresh ();
            Ok ());
        add_repository =
          (fun url ->
            c.adds ();
            match c.add_fails with
            | Some why -> Error (`Package_kit why)
            | None ->
                note c ("add " ^ url);
                let name = Filename.basename url in
                c.enabled <- c.enabled @ [ (name, url) ];
                Ok name);
        our_repository = ours;
        remove_repository =
          (fun name ->
            note c ("remove " ^ name);
            c.enabled <-
              List.filter (fun (n, _) -> not (String.equal n name)) c.enabled;
            Ok ());
        store = (fun _ -> Depot.empty);
        fetch_store =
          (fun _ ->
            c.fetch_store ();
            []);
        fetch = (fun ~url _ -> Error (url ^ ": no network here"));
        known_repositories =
          (fun () -> Result.map_error (fun why -> `Storage why) c.known);
        keep_repositories =
          (fun known ->
            match c.known with
            | Error why -> Error (`Storage why)
            | Ok _ ->
                c.known <- Ok known;
                Ok ());
        apps = (fun () -> c.apps);
        start = (fun path -> does c ("start " ^ path) ());
      };
    system =
      {
        on_airos = c.on_airos;
        read = (fun () -> c.system);
        check = (fun () -> c.found);
        install =
          (fun id ->
            note c ("install " ^ id);
            c.install ());
        cancel = (fun () -> note c "cancel");
        progress =
          (fun () ->
            {
              doing = Some "Downloading";
              fraction = c.fraction;
              stoppable = c.stoppable;
            });
        go_back = (fun v -> does c ("go back " ^ v.state) ());
        retry = does c "retry";
        keep_running = does c "keep";
        discard =
          (fun () ->
            note c "discard";
            c.system <-
              Option.map
                (fun (s : S.system) -> { s with paused = false })
                c.system;
            Ok ());
        restart = does c "restart";
        settings = (fun () -> { check_daily = true; versions_to_keep = 2 });
        set_settings = (fun _settings -> Ok ());
      };
    flag =
      (fun name ~default ->
        let is_ours = String.equal name "added sente's repository" in
        let value, set =
          R.create_signal
            (if is_ours then c.added_ours
             else default || String.equal name "show libraries")
        in
        ( value,
          fun answer ->
            if is_ours then c.added_ours <- answer;
            R.set set answer;
            Ok () ));
    text =
      (fun name ~default ->
        let value, set =
          R.create_signal
            (if String.equal name "skipped updates" then c.skipped
             else if String.equal name "skipped system update" then
               c.skipped_system
             else default)
        in
        ( value,
          fun answer ->
            R.set set answer;
            Ok () ));
    open_url = (fun url -> does c ("open " ^ url) ());
    wait;
    reopen = does_reopen c;
  }
