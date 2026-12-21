type config = {
  assestamento_ms : int64;
  scadenza_movimento_ms : int64;
  scadenza_lettura_ms : int64;
  tentativi_massimi : int;
}

type campione = { id : string; posizione : int; letture_richieste : int }

type risultato_lettura = Valore of float | Errore of string

type evento =
  | Avvia of int64 * campione list
  | Posizione_raggiunta of int64 * int64
  | Lettura of int64 * int64 * risultato_lettura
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

type fase = Inattivo | Movimento of int64 | Assestamento | Acquisizione of int64 | In_pausa | Concluso

type fotografia = {
  fase : fase;
  campione_corrente : campione option;
  pausa_richiesta : bool;
  risultati_prodotti : (campione * risultato) list;
  riepilogo : riepilogo option;
}

type t

(** Solleva Invalid_argument per configurazioni, lotti, timestamp o valori non validi,
    oppure se lo spazio degli identificatori operazione è esaurito. *)
val crea : config -> t
val applica : t -> evento -> t * effetto list
val fotografia : t -> fotografia
