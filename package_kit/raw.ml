(* What a change's thread reports: package_manager_stubs.cpp's Kind, in order.
   Only the C++ builds them. *)
type t =
  | Planned of string list * string list
  | Downloading of string * float
  | Finished of string option
  | Applying
  | Declined
