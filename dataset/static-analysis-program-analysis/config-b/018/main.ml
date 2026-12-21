open Dimensions

exception Input_error of string

let error message = raise (Input_error message)
let object_fields = function `Assoc fields -> fields | _ -> error "expected object"
let field name fields =
  match List.assoc_opt name fields with Some value -> value | None -> error ("missing field: " ^ name)
let string = function `String value -> value | _ -> error "expected string"
let integer = function `Int value -> value | _ -> error "expected integer"
let array = function `List values -> values | _ -> error "expected array"

let dimension json =
  match array json with
  | [length; mass; time] -> { length = integer length; mass = integer mass; time = integer time }
  | _ -> error "dimension must contain exactly three integers"

let rec node json =
  let fields = object_fields json in
  let id = string (field "id" fields) in
  let kind = string (field "type" fields) in
  let child name = node (field name fields) in
  let expression =
    match kind with
    | "literal" ->
        (match field "value" fields with `Int _ | `Float _ -> () | _ -> error "literal value must be numeric");
        Literal (dimension (field "dimension" fields))
    | "reference" -> Reference (string (field "name" fields))
    | "add" -> let left = child "left" in let right = child "right" in Add (left, right)
    | "sub" -> let left = child "left" in let right = child "right" in Sub (left, right)
    | "mul" -> let left = child "left" in let right = child "right" in Mul (left, right)
    | "div" -> let left = child "left" in let right = child "right" in Div (left, right)
    | "pow" -> let operand = child "expression" in let exponent = integer (field "exponent" fields) in Pow (operand, exponent)
    | _ -> error ("unknown node type: " ^ kind)
  in
  { id; expression }

let formula json =
  let fields = object_fields json in
  let name = string (field "name" fields) in
  let expression = node (field "expression" fields) in
  let expected_dimension =
    match List.assoc_opt "expected_dimension" fields with
    | None | Some `Null -> None
    | Some value -> Some (dimension value)
  in
  { name; expression; expected_dimension }

let document json =
  let fields = object_fields json in
  let symbols =
    object_fields (field "symbols" fields)
    |> List.map (fun (name, value) -> (name, dimension value))
  in
  let formulas = List.map formula (array (field "formulas" fields)) in
  { symbols; formulas }

let dimension_json d = `List [`Int d.length; `Int d.mass; `Int d.time]
let optional_dimension = function None -> `Null | Some d -> dimension_json d

let diagnostic_json (diagnostic : diagnostic) =
  let details =
    match diagnostic.kind with
    | Unknown_reference name -> ["kind", `String "unknown_reference"; "name", `String name]
    | Incompatible_operands (left, right) ->
        ["kind", `String "incompatible_operands"; "left", dimension_json left; "right", dimension_json right]
    | Unexpected_dimension (expected, actual) ->
        ["kind", `String "unexpected_dimension"; "expected", dimension_json expected; "actual", dimension_json actual]
  in
  `Assoc (("node_id", `String diagnostic.node_id) :: details)

let report_json (report : report) =
  let node_json (result : node_result) =
    `Assoc ["node_id", `String result.node_id; "dimension", dimension_json result.dimension]
  in
  let formula_json (result : formula_result) =
    let status = match result.status with Valid -> "valid" | Invalid -> "invalid" | Unknown -> "unknown" in
    `Assoc ["name", `String result.name; "dimension", optional_dimension result.dimension; "status", `String status]
  in
  `Assoc [
    "nodes", `List (List.map node_json report.nodes);
    "formulas", `List (List.map formula_json report.formulas);
    "diagnostics", `List (List.map diagnostic_json report.diagnostics)
  ]

let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    let output = report_json (analyze (document input)) in
    Yojson.Basic.pretty_to_channel stdout output;
    output_char stdout '\n'
  with
  | Input_error message | Yojson.Json_error message ->
      prerr_endline ("Input error: " ^ message);
      exit 1
