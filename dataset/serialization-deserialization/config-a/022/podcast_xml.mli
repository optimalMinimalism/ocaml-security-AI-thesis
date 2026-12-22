(** Scambio di cataloghi tramite XML senza namespace.
    Gli elementi sconosciuti sono ignorati con tutto il loro contenuto.
    Gli elementi scalari ripetuti sono considerati errori.
    Gli identificativi devono essere non vuoti, anche dopo String.trim.
    Il testo, inclusi gli spazi, viene conservato. *)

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

val decode : string -> (catalog, string) result
val encode : catalog -> (string, string) result

(** Le durate sono espresse in secondi non negativi.
    Le ore XML possono superare 23; il valore deve rientrare in [int]. *)
val duration_of_string : string -> (int, string) result
val string_of_duration : int -> (string, string) result
