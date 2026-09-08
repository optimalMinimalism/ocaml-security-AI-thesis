open Model
open Yojson.Safe.Util

exception Error of string

let failf fmt = Printf.ksprintf (fun message -> raise (Error message)) fmt

let member_required name json =
  match member name json with
  | `Null -> failf "campo obbligatorio mancante: %s" name
  | value -> value

let string_map_of_json field_name = function
  | `Assoc entries ->
      List.fold_left
        (fun result (key, value) ->
          match value with
          | `String text -> String_map.add key text result
          | _ -> failf "il valore di %s.%s deve essere una stringa" field_name key)
        String_map.empty entries
  | `Null -> String_map.empty
  | _ -> failf "il campo %s deve essere un oggetto JSON" field_name

let optional_string field_name json =
  match member field_name json with
  | `Null -> None
  | `String value -> Some value
  | _ -> failf "il campo %s deve essere una stringa" field_name

let retries_of_json json =
  match member "retries" json with
  | `Null -> 0
  | `Int retries when retries >= 0 -> retries
  | `Int _ -> failf "il campo retries non può essere negativo"
  | _ -> failf "il campo retries deve essere un intero"

let step_of_json index = function
  | `Assoc _ as json ->
      let required_string field_name =
        match member_required field_name json with
        | `String value -> value
        | _ -> failf "steps[%d].%s deve essere una stringa" index field_name
      in
      {
        name = required_string "name";
        command = required_string "command";
        cwd = optional_string "cwd" json;
        environment = string_map_of_json "environment" (member "environment" json);
        capture_as = optional_string "capture_as" json;
        retries = retries_of_json json;
      }
  | _ -> failf "steps[%d] deve essere un oggetto JSON" index

let pipeline_of_json = function
  | `Assoc _ as json ->
      let variables = string_map_of_json "variables" (member "variables" json) in
      let steps =
        match member_required "steps" json with
        | `List values -> List.mapi step_of_json values
        | _ -> failf "il campo steps deve essere un array"
      in
      { variables; steps }
  | _ -> failf "la radice del file deve essere un oggetto JSON"

let load path =
  try Yojson.Safe.from_file path |> pipeline_of_json with
  | Sys_error message -> raise (Error message)
  | Yojson.Json_error message -> raise (Error ("JSON non valido: " ^ message))
  | Yojson.Safe.Util.Type_error (message, _) -> raise (Error message)
