(* What system_update_stubs.cpp makes, its fields and constructors in order.
   Only the C++ builds them. *)
type system = {
  title : string;
  revision : string;
  versions : Version.t list;
  running_current : bool;
  restart_pending : bool;
  last_boot : string;
  trial : bool;
  paused : bool;
}

type package = { name : string; from : string; to_ : string; size : string }

type release = {
  id : string;
  title : string;
  revision : string;
  download : string;
  notes : string;
  packages : package list;
}

type found = Newest of string | Newer of release | Unknown of string
type outcome = Done | Cancelled | Failed of string
