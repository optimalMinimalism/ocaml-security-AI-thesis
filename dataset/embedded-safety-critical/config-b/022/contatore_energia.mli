(** Contatore immutabile. Tempi in millisecondi, potenze in watt. *)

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

(** La durata massima deve essere strettamente positiva. *)
val crea : int64 -> t

(** Il primo campione stabilisce il riferimento temporale.
    I successivi devono avere timestamp strettamente crescente.
    Le potenze devono essere finite.

    Solleva [Invalid_argument] per argomenti non validi, durate non
    rappresentabili come int64 positivo, overflow dei totali di durata
    o risultati energetici non finiti. Lo stato originale resta invariato. *)
val aggiungi : t -> campione -> t

val totali : t -> riepilogo

(** Restituisce i totali e un nuovo stato con contatori azzerati,
    conservando l'ultimo campione. Nessun intervallo viene interpolato
    o suddiviso al momento della chiusura. *)
val chiudi_periodo : t -> riepilogo * t
