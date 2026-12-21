(** A stop time in a trip. Times are seconds from the start of the service day. *)
type stop = {
  stop_id : string;
  stop_sequence : int;
  arrival_time : int option;
  departure_time : int option;
}

type trip = {
  trip_id : string;
  stops : stop list;
}

(** [record] is the one-based logical CSV record number, including the header.
    It is [None] when the error cannot be assigned to a record. [column] is
    the header name when the error can be assigned to a column. *)
type csv_error = {
  record : int option;
  column : string option;
  message : string;
}

val import_csv : string -> (trip list, csv_error list) result

(** Export in canonical column order, sorting trips by ID and stops by sequence.
    Raises [Invalid_argument] if a time is outside 00:00:00--47:59:59. *)
val export_csv : trip list -> string
