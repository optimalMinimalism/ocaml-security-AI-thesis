type update = { sensor : string; value : float }

(** [run ~quiet_period ~emit stream] consolida gli aggiornamenti per sensore.
    Le callback possono sovrapporsi. Alla chiusura dello stream, tutti i valori
    pendenti vengono emessi immediatamente; la promessa termina quando tutte
    le callback sono concluse. Si assume che [emit] termini senza errori.

    @raise Invalid_argument se [quiet_period] non è finito e strettamente positivo.
*)
val run :
  quiet_period:float ->
  emit:(update -> unit Lwt.t) ->
  update Lwt_stream.t ->
  unit Lwt.t
