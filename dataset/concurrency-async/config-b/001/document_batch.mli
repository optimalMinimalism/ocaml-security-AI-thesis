type document = { id : string; text : string }

(** [run ~parallelism ~transform ~on_progress documents] processes documents
    using at most [parallelism] concurrent transformations. Results retain input
    order, including when identifiers repeat. Each transformation exception is
    converted to [Error (Printexc.to_string exn)].

    [on_progress id completed] is called once per completed document; [completed]
    starts at 1. The callback must not raise. Empty input produces no callbacks.

    @raise Invalid_argument if [parallelism <= 0]. *)
val run :
  parallelism:int ->
  transform:(document -> string Lwt.t) ->
  on_progress:(string -> int -> unit) ->
  document list ->
  (document * (string, string) result) list Lwt.t
