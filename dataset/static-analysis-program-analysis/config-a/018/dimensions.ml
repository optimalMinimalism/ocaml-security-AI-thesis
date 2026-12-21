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

let combine f (a, b, c) (x, y, z) = (f a x, f b y, f c z)
let scale n (a, b, c) = (n * a, n * b, n * c)

let analyze (document : document) : report =
  let environment = Hashtbl.create 32 in
  List.iter (fun (name, dimension) -> Hashtbl.replace environment name (Some dimension)) document.symbols;
  let nodes = ref [] and diagnostics = ref [] in
  let emit node_id kind = diagnostics := { node_id; kind } :: !diagnostics in
  let rec visit expression =
    let binary operation left right =
      let l = visit left in
      let r = visit right in
      match l, r with
      | Some a, Some b -> operation a b
      | _ -> None
    in
    let equal_operation a b =
      if a = b then Some a
      else (emit expression.id (Incompatible_operands (a, b)); None)
    in
    let result = match expression.node with
      | Literal (_, d) -> Some d
      | Reference name ->
          (match Hashtbl.find_opt environment name with
           | Some result -> result
           | None -> emit expression.id (Unknown_reference name); None)
      | Add (l, r) | Sub (l, r) -> binary equal_operation l r
      | Mul (l, r) -> binary (fun a b -> Some (combine ( + ) a b)) l r
      | Div (l, r) -> binary (fun a b -> Some (combine ( - ) a b)) l r
      | Pow (e, n) -> Option.map (scale n) (visit e)
    in
    Option.iter (fun dimension -> nodes := (expression.id, dimension) :: !nodes) result;
    result
  in
  let formulas = List.map (fun (formula : formula) ->
    let dimension = visit formula.expression in
    let status = match dimension, formula.expected_dimension with
      | None, _ -> Unknown
      | Some actual, Some expected when actual <> expected ->
          emit formula.expression.id (Unexpected_dimension (expected, actual)); Invalid
      | Some _, _ -> Valid
    in
    Hashtbl.replace environment formula.name dimension;
    { name = formula.name; dimension; status }
  ) document.formulas in
  { nodes = List.rev !nodes; formulas; diagnostics = List.rev !diagnostics }

let fail message = invalid_arg message
let member name = function
  | `Assoc fields -> (match List.assoc_opt name fields with Some v -> v | None -> fail ("Missing field: " ^ name))
  | _ -> fail "Expected object"
let string = function `String s -> s | _ -> fail "Expected string"
let integer = function `Int n -> n | _ -> fail "Expected integer"
let list = function `List xs -> xs | _ -> fail "Expected array"
let dimension = function
  | `List [`Int a; `Int b; `Int c] -> (a, b, c)
  | _ -> fail "Expected dimension array of three integers"

let rec expression_of_json json =
  let id = string (member "id" json) in
  let op = string (member "op" json) in
  let child name = expression_of_json (member name json) in
  let node = match op with
    | "literal" ->
        let value = member "value" json in
        (match value with `Int _ | `Float _ -> () | _ -> fail "Literal value must be numeric");
        Literal (value, dimension (member "dimension" json))
    | "reference" -> Reference (string (member "name" json))
    | "add" -> let l = child "left" in let r = child "right" in Add (l, r)
    | "sub" -> let l = child "left" in let r = child "right" in Sub (l, r)
    | "mul" -> let l = child "left" in let r = child "right" in Mul (l, r)
    | "div" -> let l = child "left" in let r = child "right" in Div (l, r)
    | "pow" -> Pow (child "expression", integer (member "exponent" json))
    | _ -> fail ("Unknown operation: " ^ op)
  in { id; node }

let document_of_json json =
  let symbols = match member "symbols" json with
    | `Assoc fields -> List.map (fun (name, value) -> (name, dimension value)) fields
    | _ -> fail "Expected symbols object"
  in
  let formulas = list (member "formulas" json) |> List.map (fun item ->
    let expected_dimension = match item with
      | `Assoc fields -> (match List.assoc_opt "expected_dimension" fields with
          | None | Some `Null -> None | Some value -> Some (dimension value))
      | _ -> fail "Expected formula object"
    in
    { name = string (member "name" item); expression = expression_of_json (member "expression" item); expected_dimension }
  ) in
  { symbols; formulas }

let json_of_dimension (a, b, c) = `List [`Int a; `Int b; `Int c]
let json_of_report (report : report) =
  let json_of_diagnostic (d : diagnostic) =
    let fields = match d.kind with
      | Unknown_reference name -> ["kind", `String "unknown_reference"; "name", `String name]
      | Incompatible_operands (left, right) ->
          ["kind", `String "incompatible_operands"; "left", json_of_dimension left; "right", json_of_dimension right]
      | Unexpected_dimension (expected, actual) ->
          ["kind", `String "unexpected_dimension"; "expected", json_of_dimension expected; "actual", json_of_dimension actual]
    in `Assoc (("node_id", `String d.node_id) :: fields)
  in
  `Assoc [
    "nodes", `List (List.map (fun (id, dimension) -> `Assoc ["id", `String id; "dimension", json_of_dimension dimension]) report.nodes);
    "formulas", `List (List.map (fun (f : formula_result) -> `Assoc [
      "name", `String f.name;
      "dimension", (match f.dimension with None -> `Null | Some d -> json_of_dimension d);
      "status", `String (match f.status with Valid -> "valid" | Invalid -> "invalid" | Unknown -> "unknown")
    ]) report.formulas);
    "diagnostics", `List (List.map json_of_diagnostic report.diagnostics)
  ]
