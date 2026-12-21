open Reaching_defs
open Yojson.Basic.Util

let field name json = member name json
let string_field name json = to_string (field name json)
let list_field name json = to_list (field name json)

let rec expr json =
  match string_field "kind" json with
  | "const" -> Const (to_int (field "value" json))
  | "var" -> Var (string_field "name" json)
  | "binop" ->
      let op = match string_field "op" json with
        | "add" -> Add | "sub" -> Sub | "mul" -> Mul
        | s -> invalid_arg ("unknown operator: " ^ s)
      in
      Binop (op, expr (field "left" json), expr (field "right" json))
  | s -> invalid_arg ("unknown expression kind: " ^ s)

let instruction json =
  match string_field "kind" json with
  | "assign" -> Assign (string_field "target" json, expr (field "expr" json))
  | "eval" -> Eval (expr (field "expr" json))
  | s -> invalid_arg ("unknown instruction kind: " ^ s)

let block json : block = {
  id = string_field "id" json;
  instructions = List.map instruction (list_field "instructions" json);
  successors = List.map to_string (list_field "successors" json);
}

let program json : program = {
  entry = string_field "entry" json;
  parameters = List.map to_string (list_field "parameters" json);
  blocks = List.map block (list_field "blocks" json);
}

let definition = function
  | Parameter name -> `Assoc [("kind", `String "parameter"); ("name", `String name)]
  | Assignment (block, instruction) ->
      `Assoc [("kind", `String "assignment"); ("block", `String block); ("instruction", `Int instruction)]

let definitions ds = `List (List.map definition ds)

let block_result (b : block_result) =
  `Assoc [("block", `String b.block); ("in", definitions b.incoming); ("out", definitions b.outgoing)]

let use (u : use) =
  `Assoc [("block", `String u.block); ("instruction", `Int u.instruction);
          ("path", `List (List.map (fun s -> `String s) u.path));
          ("variable", `String u.variable); ("definitions", definitions u.definitions)]

let report (r : report) =
  `Assoc [("blocks", `List (List.map block_result r.blocks));
          ("uses", `List (List.map use r.uses))]

let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    let output = report (analyze (program input)) in
    Yojson.Basic.to_channel stdout output;
    output_char stdout '\n'
  with
  | Yojson.Json_error message | Invalid_argument message | Type_error (message, _) ->
      prerr_endline ("Error: " ^ message);
      exit 1
