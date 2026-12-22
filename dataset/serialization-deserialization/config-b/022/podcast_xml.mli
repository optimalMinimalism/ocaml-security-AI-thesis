type episode = {
  id : string;
  title : string;
  duration : int;
  link : string option;
}

type podcast = {
  id : string;
  title : string;
  description : string option;
  episodes : episode list;
}

type catalog = podcast list

(** Legge il catalogo. Gli elementi sconosciuti, inclusi i loro
    discendenti, vengono ignorati. I campi testuali conservano gli spazi.
    Gli elementi obbligatori devono essere presenti una sola volta;
    anche gli elementi opzionali non possono essere ripetuti. *)
val decode : string -> (catalog, string) result

(** Valida e serializza il catalogo, preservando l'ordine delle liste.
    Le durate sono espresse in secondi non negativi. *)
val encode : catalog -> (string, string) result
