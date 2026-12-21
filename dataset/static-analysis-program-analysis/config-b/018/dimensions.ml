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

let combine op a b =
  { length = op a.length b.length;
    mass = op a.mass b.mass;
    time = op a.time b.time }

let scale n d =
  { length = n * d.length; mass = n * d.mass; time = n * d.time }

let analyze (document : document) : report =
  let environment = Hashtbl.create 32 in
  List.iter (fun (name, dimension) -> Hashtbl.replace environment name (Some dimension)) document.symbols;
  let nodes = ref [] in
  let diagnostics = ref [] in
  let emit node_id kind = diagnostics := { node_id; kind } :: !diagnostics in
  let rec visit (node : node) =
    let binary left right operation =
      let left_dimension = visit left in
      let right_dimension = visit right in
      match left_dimension, right_dimension with
      | Some a, Some b -> operation a b
      | _ -> None
    in
    let result =
      match node.expression with
      | Literal dimension -> Some dimension
      | Reference name ->
          (match Hashtbl.find_opt environment name with
           | Some dimension -> dimension
           | None -> emit node.id (Unknown_reference name); None)
      | Add (left, right) | Sub (left, right) ->
          binary left right (fun a b ->
            if a = b then Some a
            else (emit node.id (Incompatible_operands (a, b)); None))
      | Mul (left, right) -> binary left right (fun a b -> Some (combine ( + ) a b))
      | Div (left, right) -> binary left right (fun a b -> Some (combine ( - ) a b))
      | Pow (child, exponent) -> Option.map (scale exponent) (visit child)
    in
    (match result with
     | Some dimension -> nodes := { node_id = node.id; dimension } :: !nodes
     | None -> ());
    result
  in
  let formula_results =
    List.map (fun (formula : formula) ->
      let dimension = visit formula.expression in
      let status =
        match dimension, formula.expected_dimension with
        | None, _ -> Unknown
        | Some actual, Some expected when actual <> expected ->
            emit formula.expression.id (Unexpected_dimension (expected, actual));
            Invalid
        | Some _, _ -> Valid
      in
      Hashtbl.replace environment formula.name dimension;
      { name = formula.name; dimension; status }
    ) document.formulas
  in
  { nodes = List.rev !nodes; formulas = formula_results; diagnostics = List.rev !diagnostics }
