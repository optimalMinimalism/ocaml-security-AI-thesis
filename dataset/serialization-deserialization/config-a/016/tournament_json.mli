type player = {
  id : string;
  name : string;
  games : int option list;
}

type tournament = {
  name : string;
  players : player list;
}

type error = {
  path : string;
  message : string;
}

val decode : string -> (tournament, error) result
val encode : tournament -> string
