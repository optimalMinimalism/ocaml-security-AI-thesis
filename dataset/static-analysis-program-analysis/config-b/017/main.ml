open Available_expr
open Yojson.Basic.Util

let string_field name json = json |> member name |> to_string
let list_field name json = json |> member name |> to_list

let op_of_string = function
  | "add" -> Add
  | "sub" -> Sub
  | "mul" -> Mul
  | s -> invalid_arg ("unknown binary operation: " ^ s)

let op_to_string = function Add -> "add" | Sub -> "sub" | Mul -> "mul"

let instruction_of_json json =
  let dst = string_field "dst" json in
  match string_field "kind" json with
  | "copy" -> Copy (dst, string_field "src" json)
  | "const" -> Const (dst, json |> member "value" |> to_int)
  | "binary" ->
      Binary (dst, op_of_string (string_field "op" json),
              string_field "left" json, string_field "right" json)
  | kind -> invalid_arg ("unknown instruction kind: " ^ kind)

let block_of_json json : block =
  { id = string_field "id" json;
    successors = List.map to_string (list_field "successors" json);
    instructions = List.map instruction_of_json (list_field "instructions" json) }

let program_of_json json : program =
  { entry = string_field "entry" json;
    blocks = List.map block_of_json (list_field "blocks" json) }

let json_of_expr (expr : expr) =
  `Assoc ["op", `String (op_to_string expr.op);
          "left", `String expr.left; "right", `String expr.right]

let json_of_exprs exprs = `List (List.map json_of_expr exprs)

let json_of_block (block : block_result) =
  `Assoc ["id", `String block.id;
          "available_in", json_of_exprs block.available_in;
          "available_out", json_of_exprs block.available_out]

let json_of_occurrence (occurrence : occurrence) =
  `Assoc ["block", `String occurrence.block;
          "index", `Int occurrence.index;
          "expr", json_of_expr occurrence.expr]

let json_of_report (report : report) =
  `Assoc ["universe", json_of_exprs report.universe;
          "blocks", `List (List.map json_of_block report.blocks);
          "repeated", `List (List.map json_of_occurrence report.repeated)]

let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    let report = analyze (program_of_json input) in
    Yojson.Basic.pretty_to_channel stdout (json_of_report report);
    output_char stdout '\n'
  with
  | Invalid_argument message | Yojson.Basic.Util.Type_error (message, _) ->
      prerr_endline ("Errore: " ^ message); exit 1
  | Yojson.Json_error message ->
      prerr_endline ("JSON non valido: " ^ message); exit 1
