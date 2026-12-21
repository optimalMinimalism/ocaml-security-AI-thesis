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

(** Legge un documento XML. I nomi degli elementi e degli attributi previsti
    sono privi di namespace. *)
val decode : string -> (catalog, string) result

(** Serializza il catalogo dopo averne verificato gli identificativi e le
    durate. Le durate sono espresse in secondi non negativi. *)
val encode : catalog -> (string, string) result
