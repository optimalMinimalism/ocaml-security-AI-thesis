open Yojson.Basic.Util
open Types

exception Config_error of string

let field_error field message =
  raise (Config_error (Printf.sprintf "Campo '%s': %s" field message))

let string_member field json =
  try json |> member field |> to_string
  with Type_error (_, _) -> field_error field "valore stringa obbligatorio mancante o non valido"

let optional_string_member field json =
  match member field json with
  | `Null -> None
  | value -> (
      try Some (to_string value)
      with Type_error (_, _) -> field_error field "deve essere una stringa")

let string_list_member field json =
  try json |> member field |> to_list |> List.map to_string
  with Type_error (_, _) -> field_error field "deve essere una lista di stringhe"

let optional_environment json =
  match member "environment" json with
  | `Null -> []
  | value -> (
      try
        value
        |> to_list
        |> List.map (fun item ->
               {
                 name = string_member "name" item;
                 value = string_member "value" item;
               })
      with Type_error (_, _) ->
        field_error "environment"
          "deve essere una lista di oggetti con campi 'name' e 'value'")

let task_of_json json =
  {
    name = string_member "name" json;
    command = string_member "command" json;
    arguments = string_list_member "arguments" json;
    working_directory = optional_string_member "working_directory" json;
    environment = optional_environment json;
  }

let workflow_of_json json =
  let workflow = string_member "workflow" json in
  let tasks =
    try json |> member "tasks" |> to_list |> List.map task_of_json
    with Type_error (_, _) -> field_error "tasks" "deve essere una lista di task"
  in
  { workflow; tasks }

let load path =
  try Yojson.Basic.from_file path |> workflow_of_json with
  | Sys_error message -> raise (Config_error message)
  | Yojson.Json_error message -> raise (Config_error ("JSON non valido: " ^ message))
