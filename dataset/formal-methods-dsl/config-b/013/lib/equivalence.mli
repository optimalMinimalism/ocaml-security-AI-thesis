val compare_json : Yojson.Basic.t -> Yojson.Basic.t -> (Yojson.Basic.t, string) result
(** Confronta due DFA. Gli errori sono prefissati da [left] o [right] e dal campo interessato. *)
