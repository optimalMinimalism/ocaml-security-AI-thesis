module String_set = Set.Make (String)
module String_map = Map.Make (String)

type expr =
  | Int of int
  | Var of string
  | Add of expr * expr
  | Mul of expr * expr

type instruction =
  | Assign of string * expr
  | Print of expr

type terminator =
  | Jump of string
  | Branch of expr * string * string
  | Return of expr option

type block = {
  id : string;
  instructions : instruction list;
  terminator : terminator;
}

type program = {
  blocks : block list;
  entry : string;
  declared_variables : string list;
  initially_initialized : string list;
}

type block_facts = {
  in_set : String_set.t;
  out_set : String_set.t;
}

type diagnostic = {
  variable : string;
  block : string;
  position : int;
}

type analysis_result = {
  reachable : String_set.t;
  facts : block_facts String_map.t;
  diagnostics : diagnostic list;
}

let successors = function
  | Jump target -> [target]
  | Branch (_, yes, no) -> [yes; no]
  | Return _ -> []

let find_reachable blocks entry =
  let rec visit seen = function
    | [] -> seen
    | id :: rest when String_set.mem id seen -> visit seen rest
    | id :: rest ->
        let block = String_map.find id blocks in
        visit (String_set.add id seen)
          (successors block.terminator @ rest)
  in
  visit String_set.empty [entry]

(* Il trasferimento dei fatti dipende solo dalle destinazioni assegnate.
   Le letture sono controllate separatamente dopo la convergenza. *)
let transfer instructions incoming =
  List.fold_left
    (fun assigned instruction ->
      match instruction with
      | Assign (variable, _) -> String_set.add variable assigned
      | Print _ -> assigned)
    incoming instructions

let expression_reads expression =
  let rec collect accumulated = function
    | Int _ -> accumulated
    | Var variable -> String_set.add variable accumulated
    | Add (left, right) | Mul (left, right) ->
        collect (collect accumulated left) right
  in
  collect String_set.empty expression

let compare_diagnostic (a : diagnostic) (b : diagnostic) =
  let by_block = String.compare a.block b.block in
  if by_block <> 0 then by_block
  else
    let by_position = Int.compare a.position b.position in
    if by_position <> 0 then by_position
    else String.compare a.variable b.variable

let analyze (program : program) =
  let blocks =
    List.fold_left
      (fun map (block : block) -> String_map.add block.id block map)
      String_map.empty program.blocks
  in
  let reachable = find_reachable blocks program.entry in
  let universe = String_set.of_list program.declared_variables in
  let initialized = String_set.of_list program.initially_initialized in
  let predecessors =
    let empty =
      String_set.fold
        (fun id map -> String_map.add id String_set.empty map)
        reachable String_map.empty
    in
    String_set.fold
      (fun source map ->
        let block = String_map.find source blocks in
        List.fold_left
          (fun map target ->
            let previous = String_map.find target map in
            String_map.add target (String_set.add source previous) map)
          map (successors block.terminator))
      reachable empty
  in
  let initial_facts =
    String_set.fold
      (fun id map ->
        String_map.add id { in_set = universe; out_set = universe } map)
      reachable String_map.empty
  in
  let equal_facts a b =
    String_set.equal a.in_set b.in_set
    && String_set.equal a.out_set b.out_set
  in
  (* Iterazione discendente dal massimo elemento del reticolo.
     L'intersezione realizza l'analisi must anche in presenza di cicli. *)
  let rec solve previous =
    let next =
      String_map.mapi
        (fun id _ ->
          let seed =
            if String.equal id program.entry then initialized else universe
          in
          let in_set =
            String_set.fold
              (fun predecessor accumulated ->
                let facts = String_map.find predecessor previous in
                String_set.inter accumulated facts.out_set)
              (String_map.find id predecessors) seed
          in
          let block = String_map.find id blocks in
          let out_set = transfer block.instructions in_set in
          { in_set; out_set })
        previous
    in
    if String_map.equal equal_facts previous next then next else solve next
  in
  let facts = solve initial_facts in
  let report block position assigned expression diagnostics =
    let missing = String_set.diff (expression_reads expression) assigned in
    String_set.fold
      (fun variable accumulated ->
        { variable; block; position } :: accumulated)
      missing diagnostics
  in
  let diagnostics =
    String_map.fold
      (fun id block_facts diagnostics ->
        let block = String_map.find id blocks in
        let assigned, position, diagnostics =
          List.fold_left
            (fun (assigned, position, diagnostics) instruction ->
              match instruction with
              | Assign (variable, expression) ->
                  let diagnostics =
                    report id position assigned expression diagnostics
                  in
                  (String_set.add variable assigned, position + 1, diagnostics)
              | Print expression ->
                  (assigned, position + 1,
                   report id position assigned expression diagnostics))
            (block_facts.in_set, 0, diagnostics) block.instructions
        in
        match block.terminator with
        | Jump _ | Return None -> diagnostics
        | Branch (expression, _, _) | Return (Some expression) ->
            report id position assigned expression diagnostics)
      facts []
    |> List.sort_uniq compare_diagnostic
  in
  { reachable; facts; diagnostics }
