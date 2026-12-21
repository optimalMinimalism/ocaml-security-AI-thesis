(** A completed game has a score; [None] denotes a game not yet played. *)
type player = {
  id : string;
  name : string;
  games : int option list;
}

type tournament = {
  name : string;
  players : player list;
}

(** [path] is a JSONPath-style location, beginning with [$]. *)
type error = {
  path : string;
  message : string;
}

(** Decode version 1 or 2. Version 1 player IDs are generated as p1, p2, ... *)
val decode : string -> (tournament, error) result

(** Encode a tournament as version 2 JSON. *)
val encode : tournament -> string
