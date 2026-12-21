(** Confronta due DFA. Gli errori indicano il lato (left/right) e il campo.
    Le transizioni mancanti conducono a un pozzo implicito non accettante.
    Il testimone restituito è minimo per lunghezza, poi per String.compare. *)
val compare_json :
  Yojson.Basic.t -> Yojson.Basic.t -> (Yojson.Basic.t, string) result

(** Come [compare_json], ma usa i nomi forniti nelle diagnostiche. *)
val compare_json_named :
  left_name:string -> right_name:string ->
  Yojson.Basic.t -> Yojson.Basic.t -> (Yojson.Basic.t, string) result
