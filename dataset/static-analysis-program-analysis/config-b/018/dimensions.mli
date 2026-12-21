type dimension = { length : int; mass : int; time : int }

type node = { id : string; expression : expression }
and expression =
  | Literal of dimension
  | Reference of string
  | Add of node * node
  | Sub of node * node
  | Mul of node * node
  | Div of node * node
  | Pow of node * int

type formula = {
  name : string;
  expression : node;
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
type node_result = { node_id : string; dimension : dimension }
type report = {
  nodes : node_result list;
  formulas : formula_result list;
  diagnostics : diagnostic list;
}

val analyze : document -> report
