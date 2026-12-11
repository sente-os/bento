(** A small round button of a sign, which shows how far its work is. *)

type sign = Install | Update | Uninstall
type progress = Ready | Turning of float | Filled of float

val make :
  sign:sign Guitype.Reactive.accessor ->
  tip:string Guitype.Reactive.accessor ->
  ?progress:progress Guitype.Reactive.accessor ->
  on_click:(unit -> unit) ->
  unit ->
  Guitype.View.t
