type update = { sensor : string; value : float }

(** [run ~quiet_period ~emit stream] consolida gli aggiornamenti separatamente
    per sensore. Le callback possono sovrapporsi. Alla chiusura dello stream,
    emette subito i valori pendenti e attende tutte le callback.

    [quiet_period] deve essere finito e strettamente positivo, altrimenti
    viene sollevata [Invalid_argument]. [emit] deve terminare senza errori. *)
val run :
  quiet_period:float ->
  emit:(update -> unit Lwt.t) ->
  update Lwt_stream.t ->
  unit Lwt.t
