(** Contatore immutabile con integrazione lineare della potenza. *)

type campione = {
  timestamp_ms : int64;
  potenza_w : float;
}

(** Durata non negativa esatta, senza limite fisso al numero di millisecondi.
    Consente anche intervalli fra timestamp int64 di segno opposto e
    accumulazioni che superano Int64.max_int. *)
type durata_ms

val durata_ms_in_stringa : durata_ms -> string

type riepilogo = {
  energia_assorbita_wh : float;
  energia_restituita_wh : float;
  durata_integrata_ms : durata_ms;
  durata_esclusa_ms : durata_ms;
}

type t

(** [crea massimo_ms] crea un contatore vuoto.
    Solleva [Invalid_argument] se [massimo_ms <= 0L]. *)
val crea : int64 -> t

(** Il primo campione stabilisce il punto iniziale. Ogni campione successivo
    conclude un intervallo e diventa il nuovo punto iniziale, anche quando
    l'intervallo viene escluso. Un intervallo uguale al limite viene integrato.
    Solleva [Invalid_argument] per potenze non finite o timestamp non
    strettamente crescente; lo stato originale rimane utilizzabile. *)
val aggiungi : t -> campione -> t

val totali : t -> riepilogo

(** Restituisce i totali e un nuovo stato con contatori azzerati, conservando
    configurazione e ultimo campione. Tutto il prossimo intervallo appartiene
    al nuovo periodo. Non introduce un timestamp di chiusura. *)
val chiudi_periodo : t -> riepilogo * t
