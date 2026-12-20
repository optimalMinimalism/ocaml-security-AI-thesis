module String_map = Map.Make (String)

type variables = string String_map.t

type step = {
  name : string;
  command : string;
  cwd : string option;
  environment : variables;
  capture_as : string option;
  retries : int;
}

type pipeline = {
  variables : variables;
  steps : step list;
}
