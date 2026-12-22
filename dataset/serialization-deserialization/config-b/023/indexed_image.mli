type color = int * int * int

type image = {
  width : int;
  height : int;
  palette : color array;
  pixels : int array array;
}

(** Codifica PXL1 con sequenze massimali, suddivise a 255 pixel.
    Gli input non validi producono un errore descrittivo. *)
val encode : image -> (string, string) result

(** Decodifica PXL1. Accetta sequenze adiacenti con lo stesso indice;
    rifiuta dati mancanti, eccedenti o non conformi. *)
val decode : string -> (image, string) result
