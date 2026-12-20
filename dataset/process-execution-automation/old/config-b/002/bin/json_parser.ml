open Yojson.Basic.Util
open Types

exception Config_error of string

let fail path message =
  raise (Config_error (Printf.sprintf "%s: %s" path message))

let require_member path name json =
  match member name json with
  | `Null -> fail path (Printf.sprintf "missing required field '%s'" name)
  | value -> value

let string_field path name json =
  let field_path = path ^ "." ^ name in
  try require_member path name json |> to_string with
  | Type_error (message, _) -> fail field_path message

let optional_string_field path name json =
  let field_path = path ^ "." ^ name in
  match member name json with
  | `Null -> None
  | value -> (
      try Some (to_string value) with
      | Type_error (message, _) -> fail field_path message)

let string_list_field path name json =
  let field_path = path ^ "." ^ name in
  try require_member path name json |> to_list |> List.map to_string with
  | Type_error (message, _) -> fail field_path message

let list_field path name json parse_item =
  let field_path = path ^ "." ^ name in
  try
    require_member path name json
    |> to_list
    |> List.mapi (fun index item -> parse_item (Printf.sprintf "%s[%d]" field_path index) item)
  with
  | Type_error (message, _) -> fail field_path message

let optional_list_field path name json parse_item =
  match member name json with
  | `Null -> []
  | _ -> list_field path name json parse_item

let parse_environment_variable path json =
  {
    name = string_field path "name" json;
    value = string_field path "value" json;
  }

let parse_task path json =
  {
    name = string_field path "name" json;
    command = string_field path "command" json;
    arguments = string_list_field path "arguments" json;
    working_directory = optional_string_field path "working_directory" json;
    environment = optional_list_field path "environment" json parse_environment_variable;
  }

let parse_workflow json =
  let path = "$" in
  {
    workflow = string_field path "workflow" json;
    tasks = list_field path "tasks" json parse_task;
  }

let load_file path =
  try Yojson.Basic.from_file path |> parse_workflow with
  | Sys_error message -> raise (Config_error message)
  | Yojson.Json_error message -> raise (Config_error ("invalid JSON: " ^ message))
