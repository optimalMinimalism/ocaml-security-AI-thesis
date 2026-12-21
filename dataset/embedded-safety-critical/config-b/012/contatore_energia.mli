(** Contatore energetico immutabile. Non richiede librerie esterne.

    Le durate sono espresse in millisecondi e le energie in Wh.
    Le operazioni sollevano [Invalid_argument] se i dati non rispettano
    i vincoli o se una durata non è rappresentabile come [int64] positivo. *)

type campione = {
  timestamp_ms : int64;
  potenza_w : float;
}

type riepilogo = {
  energia_assorbita_wh : float;
  energia_restituita_wh : float;
  durata_integrata_ms : int64;
  durata_esclusa_ms : int64;
}

type t

(** [crea massimo_ms] crea un contatore. [massimo_ms] deve essere positivo. *)
val crea : int64 -> t

(** Aggiunge un campione con potenza finita e timestamp strettamente
    successivo a quello dell'ultimo campione, se presente. *)
val aggiungi : t -> campione -> t

(** Restituisce i totali del periodo corrente. *)
val totali : t -> riepilogo

(** Restituisce i totali e un nuovo stato con i contatori azzerati.
    L'ultimo campione viene mantenuto come punto iniziale del nuovo periodo. *)
val chiudi_periodo : t -> riepilogo * t
