(** Fetching over the network, with Haiku's own network kit. *)

val fetch : url:string -> string -> (unit, string) result
(** [fetch ~url file] downloads [url] into [file], anew, on a system thread, so
    its fiber goes on. An answer other than success is an error, and leaves no
    [file]. *)
