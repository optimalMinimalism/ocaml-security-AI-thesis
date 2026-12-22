(** Archivio in memoria, condiviso dalle route del processo.
    Le operazioni sono sincrone e destinate al singolo dominio Dream.
    Le date sono stringhe di calendario YYYY-MM-DD validate con Ptime. *)

type reading = {
  date : string;
  litres : int64;
}

type consumption = {
  from_reading : reading;
  to_reading : reading;
  litres : int64;
}

type error =
  | Bad_request of string
  | Conflict of string
  | Not_found of string

val put : id:string -> date:string -> litres:int64 -> (reading, error) result

val list_readings :
  id:string -> from_date:string -> to_date:string ->
  (reading list, error) result

val consumption :
  id:string -> from_date:string -> to_date:string ->
  (consumption, error) result

val routes : unit -> Dream.route list
