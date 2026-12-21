type config = {
  assestamento_ms : int64;
  movimento_ms : int64;
  lettura_ms : int64;
  max_tentativi : int;
}

type campione = { id : string; posizione : int; letture : int }

type esito =
  | Misurato of { media : float; numero_letture : int }
  | Non_misurato of string
  | Non_elaborato

type risultato = { campione : campione; esito : esito }

type motivo_lotto =
  | Completato
  | Movimento_scaduto of string
  | Annullato

type riepilogo = { motivo : motivo_lotto; risultati : risultato list }

type evento =
  | Avvia of int64 * campione list
  | Posizione_raggiunta of int64 * int64
  | Lettura of int64 * int64 * (float, string) result
  | Tick of int64
  | Pausa of int64
  | Riprendi of int64
  | Annulla of int64

type effetto =
  | Muovi of { operazione : int64; campione : campione }
  | Acquisisci of { operazione : int64; campione : campione }
  | Arresta
  | Campione_concluso of risultato
  | Lotto_concluso of riepilogo
  | Avvio_rifiutato

type fase =
  | Inattivo
  | Movimento of int64
  | Assestamento
  | Acquisizione of int64
  | In_pausa
  | Terminato of motivo_lotto

type fotografia = {
  fase : fase;
  campione_corrente : campione option;
  pausa_richiesta : bool;
  risultati : risultato list;
}

type t

(** Configurazioni e lotti non validi sollevano [Invalid_argument].
    Lo stesso vale per timestamp decrescenti e identificatori esauriti.
    Gli stati sono immutabili: conservare quello restituito da [applica]. *)
val crea : config -> t
val applica : t -> evento -> t * effetto list
val fotografia : t -> fotografia
