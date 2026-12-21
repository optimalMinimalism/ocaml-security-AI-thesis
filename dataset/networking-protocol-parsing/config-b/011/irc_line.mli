(** Parser per singole righe IRC. Le posizioni degli errori sono indici di byte
    a partire da zero; l'indice della fine della riga indica input mancante. *)

type command = Named of string | Numeric of int
type tag = string * string option

type message = {
  tags : tag list;
  prefix : string option;
  command : command;
  params : string list;
}

type error = {
  position : int;
  description : string;
}

(** Accetta un terminatore CRLF facoltativo. I comandi testuali sono composti
    da lettere ASCII; le risposte numeriche da esattamente tre cifre ASCII.
    Gli spazi ASCII separano i campi; non sono ammessi spazi iniziali. *)
val parse : string -> (message, error) result
