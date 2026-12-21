(** Archivio JSON Lines con transazioni atomiche. I percorsi JSON usano
    la forma $.campo[indice]. Le righe sono numerate da uno. *)
type book = { id : string; title : string }
type reader = { id : string; name : string }
type loan = { id : string; book_id : string; reader_id : string }

(** Stato coerente; i prestiti fanno riferimento alle entità tramite ID.
    Gli ID sono univoci per categoria. L'ordine interno non è significativo. *)
type state = private {
  books : book list;
  readers : reader list;
  loans : loan list;
}

val empty_state : state

type op =
  | Add_book of book
  | Add_reader of reader
  | Lend of loan
  | Return of string

type record =
  | Header of int
  | Snapshot of {
      revision : int;
      books : book list;
      readers : reader list;
      loans : loan list;
    }
  | Begin of string
  | Event of { tx_id : string; revision : int; op : op }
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

(** Il codec controlla struttura, campi obbligatori, versione e revisioni
    non negative. I controlli relazionali e di sequenza avvengono in [load].
    Campi sconosciuti sono ignorati. In caso di chiavi duplicate viene
    utilizzata la prima occorrenza. *)
val record_to_json : record -> Yojson.Safe.t
val record_of_json : Yojson.Safe.t -> (record, decode_error) result

(** Interrompe al primo errore; restituisce sempre l'ultimo stato confermato.
    Una transazione incompleta a EOF è scartata con un avviso sulla sua riga
    di apertura. Header o snapshot mancanti sono errori sulla riga successiva
    all'ultima riga fisica. Un newline finale non crea una riga aggiuntiva. *)
val load : string -> load_result

(** Produce header e snapshot con liste ordinate per ID e newline finale.
    Solleva [Invalid_argument] per una revisione negativa. *)
val compact : state -> revision:int -> string
