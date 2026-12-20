exception Config_error of string
exception Undefined_variable of string

type step = {
  name : string;
  command : string;
  cwd : string option;
  environment : (string * string) list;
  capture_as : string option;
  retries : int;
}

type t = {
  variables : (string * string) list;
  steps : step list;
}

let fail context message = raise (Config_error (context ^ ": " ^ message))

let as_object context = function
  | `Assoc fields -> fields
  | _ -> fail context "expected a JSON object"

let required_string context key fields =
  match List.assoc_opt key fields with
  | Some (`String value) -> value
  | Some _ -> fail context (Printf.sprintf "field %S must be a string" key)
  | None -> fail context (Printf.sprintf "missing required field %S" key)

let optional_string context key fields =
  match List.assoc_opt key fields with
  | None | Some `Null -> None
  | Some (`String value) -> Some value
  | Some _ -> fail context (Printf.sprintf "field %S must be a string" key)

let string_map context = function
  | `Assoc entries ->
      List.map
        (fun (key, value) ->
          match value with
          | `String text -> (key, text)
          | _ ->
              fail context
                (Printf.sprintf "value associated with %S must be a string" key))
        entries
  | _ -> fail context "expected an object whose values are strings"

let optional_string_map context key fields =
  match List.assoc_opt key fields with
  | None | Some `Null -> []
  | Some json -> string_map (context ^ "." ^ key) json

let optional_nonnegative_int context key fields =
  match List.assoc_opt key fields with
  | None | Some `Null -> 0
  | Some (`Int value) when value >= 0 -> value
  | Some (`Int _) -> fail context (Printf.sprintf "field %S cannot be negative" key)
  | Some _ -> fail context (Printf.sprintf "field %S must be an integer" key)

let parse_step index json =
  let context = Printf.sprintf "steps[%d]" index in
  let fields = as_object context json in
  let capture_as = optional_string context "capture_as" fields in
  (match capture_as with
  | Some "" -> fail context "field \"capture_as\" cannot be empty"
  | _ -> ());
  {
    name = required_string context "name" fields;
    command = required_string context "command" fields;
    cwd = optional_string context "cwd" fields;
    environment = optional_string_map context "environment" fields;
    capture_as;
    retries = optional_nonnegative_int context "retries" fields;
  }

let load path =
  let json =
    try Yojson.Safe.from_file path with
    | Sys_error message -> raise (Config_error message)
    | Yojson.Json_error message ->
        raise (Config_error (Printf.sprintf "invalid JSON in %S: %s" path message))
  in
  let fields = as_object "pipeline" json in
  let variables =
    match List.assoc_opt "variables" fields with
    | None | Some `Null -> []
    | Some value -> string_map "pipeline.variables" value
  in
  let steps =
    match List.assoc_opt "steps" fields with
    | Some (`List values) -> List.mapi parse_step values
    | Some _ -> fail "pipeline" "field \"steps\" must be an array"
    | None -> fail "pipeline" "missing required field \"steps\""
  in
  { variables; steps }

let variables_of_bindings bindings =
  let table = Hashtbl.create (max 16 (List.length bindings)) in
  List.iter (fun (name, value) -> Hashtbl.replace table name value) bindings;
  table

let expand variables text =
  let length = String.length text in
  let output = Buffer.create length in
  let rec copy_from position =
    if position >= length then Buffer.contents output
    else
      match String.index_from_opt text position '$' with
      | None ->
          Buffer.add_substring output text position (length - position);
          Buffer.contents output
      | Some dollar ->
          Buffer.add_substring output text position (dollar - position);
          if dollar + 1 < length && text.[dollar + 1] = '{' then
            match String.index_from_opt text (dollar + 2) '}' with
            | None ->
                raise
                  (Config_error
                     (Printf.sprintf "unterminated variable reference in %S" text))
            | Some closing ->
                let name = String.sub text (dollar + 2) (closing - dollar - 2) in
                if name = "" then
                  raise (Config_error (Printf.sprintf "empty variable reference in %S" text));
                (match Hashtbl.find_opt variables name with
                | Some value -> Buffer.add_string output value
                | None -> raise (Undefined_variable name));
                copy_from (closing + 1)
          else (
            Buffer.add_char output '$';
            copy_from (dollar + 1))
  in
  copy_from 0

let parse_binding argument =
  match String.index_opt argument '=' with
  | Some separator when separator > 0 ->
      let name = String.sub argument 0 separator in
      let value =
        String.sub argument (separator + 1) (String.length argument - separator - 1)
      in
      (name, value)
  | _ ->
      raise
        (Config_error
           (Printf.sprintf
              "invalid command-line variable %S (expected NOME=VALORE)" argument))
