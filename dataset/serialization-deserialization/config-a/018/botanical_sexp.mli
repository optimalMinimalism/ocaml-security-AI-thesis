type flowering = { start_month : int; end_month : int }

type node =
  | Group of group
  | Species of species
and group = { name : string; children : node list }
and species = {
  scientific : string;
  common : string list;
  flowering : flowering option;
}

type path_element = Field of string | Index of int

type error = { path : path_element list; message : string }

val of_string : string -> (node, error) result
val to_string : node -> string
