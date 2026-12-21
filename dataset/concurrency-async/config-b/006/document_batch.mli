type document = { id : string; text : string }

(** [run] processes documents concurrently, preserving input order in the
    result. [parallelism] must be strictly positive; otherwise [run] raises
    [Invalid_argument]. Progress is reported once per completed document. *)
val run :
  parallelism:int ->
  transform:(document -> string Lwt.t) ->
  on_progress:(string -> int -> unit) ->
  document list ->
  (document * (string, string) result) list Lwt.t
