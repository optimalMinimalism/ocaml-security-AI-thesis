(** Archivio immutabile. I percorsi JSON usano la notazione $.campo[indice]. *)
type book = { id : string; title : string }
type reader = { id : string; name : string }
type loan_ref = { id : string; book_id : string; reader_id : string }

(** Un prestito nello stato contiene le entità risolte. *)
type loan = { id : string; book : book; reader : reader }
type state = { books : book list; readers : reader list; loans : loan list }
type snapshot = {
  revision : int;
  books : book list;
  readers : reader list;
  loans : loan_ref list;
}
type operation =
  | Add_book of book
  | Add_reader of reader
  | Lend of loan_ref
  | Return of string

type record =
  | Header of int
  | Snapshot of snapshot
  | Begin of string
  | Event of { tx_id : string; revision : int; op : operation }
  | Commit of string
  | Abort of string

type decode_error = { path : string; message : string }
type load_error = { line : int; path : string option; message : string }
type warning = { line : int; message : string }
type load_result = {
  state : state;
  revision : int;
  warnings : warning list;
  error : load_error option;
}

val empty_state : state

(** Il codec verifica struttura, campi obbligatori, versione e revisioni
    non negative. I vincoli relazionali sono verificati da [load].
    Campi aggiuntivi sono ignorati; campi noti duplicati sono rifiutati.
    Gli interi devono essere rappresentabili come [int] OCaml. *)
val record_to_json : record -> Yojson.Safe.t
val record_of_json : Yojson.Safe.t -> (record, decode_error) result

(** Si ferma al primo errore. Stato e revisione sono sempre quelli
    confermati. Le righe fisiche, incluse quelle vuote, sono numerate da 1.
    Per record obbligatori mancanti, l'errore indica la riga successiva
    all'ultima riga fisica. Una transazione incompleta a EOF è scartata
    con un avviso riferito alla sua riga di apertura. *)
val load : string -> load_result

(** Produce due record e una newline finale, ordinando tutte le liste per
    identificativo. Solleva [Invalid_argument] per revisioni negative o
    stati incoerenti, anche se costruiti direttamente dal chiamante. *)
val compact : state -> revision:int -> string
