type document = { id : string; text : string }

(** [run ~parallelism ~transform ~on_progress documents] elabora i
    documenti con al massimo [parallelism] trasformazioni contemporanee.
    I risultati mantengono l'ordine di ingresso, anche con ID ripetuti.
    Le eccezioni delle trasformazioni diventano errori testuali.
    [on_progress] viene chiamata una volta per documento terminato con
    il suo ID e il totale dei documenti terminati; non deve sollevare
    eccezioni.
    @raise Invalid_argument se [parallelism <= 0]. *)
val run :
  parallelism:int ->
  transform:(document -> string Lwt.t) ->
  on_progress:(string -> int -> unit) ->
  document list ->
  (document * (string, string) result) list Lwt.t
