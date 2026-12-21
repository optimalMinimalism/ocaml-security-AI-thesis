type stop = {
  stop_id : string;
  stop_sequence : int;
  arrival_time : int option;
  departure_time : int option;
}

type trip = { trip_id : string; stops : stop list }

type csv_error = {
  record : int;
  column : string option;
  message : string;
}

(** Logical records are numbered from 1, including the header. *)
val import_csv : string -> (trip list, csv_error list) result

(** Raises [Invalid_argument] if a time is outside 00:00:00–47:59:59. *)
val export_csv : trip list -> string
