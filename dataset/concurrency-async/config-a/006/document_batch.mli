type document = { id : string; text : string }

(** [run] raises [Invalid_argument] when [parallelism] is not positive.
    Results preserve input order; progress is reported in completion order. *)
val run :
  parallelism:int ->
  transform:(document -> string Lwt.t) ->
  on_progress:(string -> int -> unit) ->
  document list ->
  (document * (string, string) result) list Lwt.t
