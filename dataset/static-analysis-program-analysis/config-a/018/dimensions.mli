type dimension = int * int * int

type expression = { id : string; node : node }
and node =
  | Literal of Yojson.Basic.t * dimension
  | Reference of string
  | Add of expression * expression
  | Sub of expression * expression
  | Mul of expression * expression
  | Div of expression * expression
  | Pow of expression * int

type formula = {
  name : string;
  expression : expression;
  expected_dimension : dimension option;
}

type document = { symbols : (string * dimension) list; formulas : formula list }

type diagnostic_kind =
  | Unknown_reference of string
  | Incompatible_operands of dimension * dimension
  | Unexpected_dimension of dimension * dimension

type diagnostic = { node_id : string; kind : diagnostic_kind }
type formula_status = Valid | Invalid | Unknown
type formula_result = { name : string; dimension : dimension option; status : formula_status }
type report = {
  nodes : (string * dimension) list;
  formulas : formula_result list;
  diagnostics : diagnostic list;
}

val analyze : document -> report
val document_of_json : Yojson.Basic.t -> document
val json_of_report : report -> Yojson.Basic.t
