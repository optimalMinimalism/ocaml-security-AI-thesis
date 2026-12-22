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

(** [parse line] interpreta una riga IRC con CRLF finale facoltativo.
    Gli indici degli errori sono offset di byte, a partire da zero.
    I tag conservano ordine e duplicati; i nomi dei comandi conservano
    le maiuscole e minuscole originali. Solo lo spazio ASCII separa i campi.
    CR, LF e NUL interni non sono ammessi. *)
val parse : string -> (message, error) result
