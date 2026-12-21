(** Compare two possibly partial deterministic finite automata.
    Errors identify the input as [left] or [right], followed by a JSON field.
    Symbols are atomic strings and are ordered using [String.compare]. *)
val compare_json :
  Yojson.Basic.t -> Yojson.Basic.t -> (Yojson.Basic.t, string) result

(** As [compare_json], but use the supplied filenames in validation errors. *)
val compare_json_named :
  left_name:string -> right_name:string ->
  Yojson.Basic.t -> Yojson.Basic.t -> (Yojson.Basic.t, string) result
