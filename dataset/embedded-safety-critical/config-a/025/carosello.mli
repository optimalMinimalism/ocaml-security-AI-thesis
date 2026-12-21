type config = {
  assestamento_ms : int64;
  movimento_ms : int64;
  lettura_ms : int64;
  max_tentativi : int;
}

type campione = { id : string; posizione : int; letture_richieste : int }

type evento =
  | Avvia of int64 * campione list
  | Posizione_raggiunta of int64 * int64
  | Lettura of int64 * int64 * (float, string) result
  | Tick of int64
  | Pausa of int64
  | Riprendi of int64
  | Annulla of int64

type risultato =
  | Misurato of { media : float; letture : int }
  | Non_misurato of string
  | Non_elaborato

type esito_campione = { campione : campione; risultato : risultato }
type motivo = Completato | Movimento_scaduto of string | Annullato
type riepilogo = { motivo : motivo; risultati : esito_campione list }

type effetto =
  | Muovi of { operazione : int64; campione : campione }
  | Acquisisci of { operazione : int64; campione : campione }
  | Arresta
  | Campione_concluso of esito_campione
  | Lotto_concluso of riepilogo
  | Avvio_rifiutato of string

(* None indica una scadenza oltre il massimo timestamp rappresentabile. *)
type fase =
  | Inattivo
  | Movimento of { operazione : int64; scadenza : int64 option }
  | Assestamento of { scadenza : int64 option }
  | Acquisizione of { operazione : int64; scadenza : int64 option }
  | In_pausa
  | Concluso

type fotografia = {
  fase : fase;
  campione_corrente : campione option;
  pausa_richiesta : bool;
  risultati : esito_campione list;
  riepilogo : riepilogo option;
}

type t

(* Configurazione non valida: Invalid_argument. *)
val crea : config -> t

(* Timestamp decrescenti: Invalid_argument.
   Lotti non validi: Avvio_rifiutato.
   Valori non finiti: errore di lettura "valore non finito".
   Esaurimento degli identificatori int64: Failure, senza riutilizzo di ID. *)
val applica : t -> evento -> t * effetto list
val fotografia : t -> fotografia
