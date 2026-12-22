type image = {
  width : int;
  height : int;
  palette : (int * int * int) array;
  pixels : int array array;
}

(** Serializza l'immagine in formato PXL1. Le sequenze sono massimali,
    salvo la divisione alla lunghezza massima di 255 pixel.
    Restituisce un errore se l'immagine non è valida. *)
val encode : image -> (string, string) result

(** Legge esattamente un'immagine PXL1. Accetta sequenze adiacenti con
    lo stesso indice e rifiuta dati mancanti, eccedenti o non validi. *)
val decode : string -> (image, string) result
