type t = {
  source : string;
  output : string;
  label : string;
  excludes : string list;
  destination : string option;
}

let is_blank s =
  String.for_all (function ' ' | '\t' | '\n' | '\r' -> true | _ -> false) s

let make ~source ~output ~label ~excludes ~destination =
  if is_blank source then Error "Il percorso sorgente non puo' essere vuoto."
  else if is_blank output then Error "Il percorso di output non puo' essere vuoto."
  else if is_blank label then Error "L'etichetta non puo' essere vuota."
  else Ok { source; output; label; excludes; destination }
