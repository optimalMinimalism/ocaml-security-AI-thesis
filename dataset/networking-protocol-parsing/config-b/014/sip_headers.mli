(** Parsing delle righe iniziali e delle intestazioni SIP. *)

type start_line =
  | Request of { meth : string; uri : string }
  | Response of { status_code : int; reason : string }

type header = { name : string; value : string }

type message = {
  start_line : start_line;
  headers : header list;
  rest : string;
}

type error = { line : int; description : string }

(** [parse input] richiede CRLF per ogni riga fino alla riga vuota inclusa.
    I byte successivi sono restituiti senza interpretazione in [rest]. *)
val parse : string -> (message, error) result

(** Restituisce tutti i valori corrispondenti, nell'ordine originale.
    Il nome cercato viene normalizzato come i nomi delle intestazioni. *)
val find_all : message -> string -> string list
