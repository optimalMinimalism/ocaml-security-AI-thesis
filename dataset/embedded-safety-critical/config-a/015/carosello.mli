(** Nessuna dipendenza esterna: è sufficiente la libreria standard di OCaml 5.x.
    I timestamp devono essere non decrescenti. Le durate sono in millisecondi. *)

type config = {
  assestamento : int64;
  scadenza_movimento : int64;
  scadenza_lettura : int64;
  tentativi_massimi : int;
}

type campione = { id : string; posizione : int; letture_richieste : int }

type esito_lettura = Valore of float | Errore of string

type evento =
  | Avvia of int64 * campione list
  | Posizione_raggiunta of int64 * int64
  | Lettura of int64 * int64 * esito_lettura
  | Tick of int64
  | Pausa of int64
  | Riprendi of int64
  | Annulla of int64

type risultato =
  | Misurato of { media : float; numero_letture : int }
  | Non_misurato of string
  | Non_elaborato

type motivo_lotto = Completato | Movimento_scaduto of string | Annullato

type riepilogo = { motivo : motivo_lotto; risultati : (campione * risultato) list }

type effetto =
  | Muovi of int64 * campione
  | Acquisisci of int64 * campione
  | Arresta
  | Campione_concluso of campione * risultato
  | Lotto_concluso of riepilogo
  | Avvio_rifiutato

type fase = Inattivo | Movimento | Assestamento | Acquisizione | In_pausa | Concluso

type fotografia = {
  fase : fase;
  campione_corrente : campione option;
  pausa_richiesta : bool;
  risultati_prodotti : (campione * risultato) list;
  riepilogo : riepilogo option;
}

type t

(** Solleva [Invalid_argument] per configurazioni non valide. *)
val crea : config -> t

(** Solleva [Invalid_argument] per timestamp decrescenti, lotti non validi,
    valori non finiti o esaurimento degli identificatori di operazione.
    Un avvio rifiutato non valida il lotto proposto. *)
val applica : t -> evento -> t * effetto list
val fotografia : t -> fotografia
