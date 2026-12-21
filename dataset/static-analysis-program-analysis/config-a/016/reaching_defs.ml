type expr = Const of int | Var of string | Binop of binop * expr * expr
and binop = Add | Sub | Mul

type instruction = Assign of string * expr | Eval of expr
type block = { id : string; instructions : instruction list; successors : string list }
type program = { entry : string; parameters : string list; blocks : block list }
type definition = Parameter of string | Assignment of string * int
type block_result = { block : string; incoming : definition list; outgoing : definition list }
type use = { block : string; instruction : int; path : string list; variable : string; definitions : definition list }
type report = { blocks : block_result list; uses : use list }

module DefSet = Set.Make (struct type t = definition let compare = compare end)
module StringMap = Map.Make (String)
module StringSet = Set.Make (String)

let analyze (p : program) =
  let graph = List.fold_left (fun m (b : block) -> StringMap.add b.id b m) StringMap.empty p.blocks in
  let rec visit seen = function
    | [] -> seen
    | id :: rest when StringSet.mem id seen -> visit seen rest
    | id :: rest ->
        let b = StringMap.find id graph in
        visit (StringSet.add id seen) (b.successors @ rest)
  in
  let reachable = visit StringSet.empty [p.entry] in
  let ids = StringSet.elements reachable in
  let variables = ref DefSet.empty in
  let names = Hashtbl.create 32 in
  List.iter (fun name -> let d = Parameter name in variables := DefSet.add d !variables; Hashtbl.replace names d name) p.parameters;
  List.iter (fun id ->
    let b = StringMap.find id graph in
    List.iteri (fun i -> function
      | Assign (name, _) -> let d = Assignment (id, i) in variables := DefSet.add d !variables; Hashtbl.replace names d name
      | Eval _ -> ()) b.instructions) ids;
  let initial = List.fold_left (fun s name -> DefSet.add (Parameter name) s) DefSet.empty p.parameters in
  let replace name d state =
    DefSet.add d (DefSet.filter (fun old -> Hashtbl.find names old <> name) state)
  in
  let transfer id state =
    let b = StringMap.find id graph in
    List.fold_left (fun (i, state) ins ->
      let state = match ins with Assign (name, _) -> replace name (Assignment (id, i)) state | Eval _ -> state in
      (i + 1, state)) (0, state) b.instructions |> snd
  in
  let incoming = Hashtbl.create 32 and outgoing = Hashtbl.create 32 in
  List.iter (fun id -> Hashtbl.add incoming id DefSet.empty; Hashtbl.add outgoing id DefSet.empty) ids;
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter (fun id ->
      let start = if id = p.entry then initial else DefSet.empty in
      let input = List.fold_left (fun acc pred ->
        let b = StringMap.find pred graph in
        if List.mem id b.successors then DefSet.union acc (Hashtbl.find outgoing pred) else acc) start ids in
      let output = transfer id input in
      if not (DefSet.equal input (Hashtbl.find incoming id)) || not (DefSet.equal output (Hashtbl.find outgoing id)) then changed := true;
      Hashtbl.replace incoming id input; Hashtbl.replace outgoing id output) ids
  done;
  let results = List.map (fun id -> { block = id; incoming = DefSet.elements (Hashtbl.find incoming id); outgoing = DefSet.elements (Hashtbl.find outgoing id) }) ids in
  let uses = ref [] in
  List.iter (fun id ->
    let state = ref (Hashtbl.find incoming id) in
    let rec collect i path = function
      | Const _ -> ()
      | Var variable ->
          let definitions = DefSet.elements (DefSet.filter (fun d -> Hashtbl.find names d = variable) !state) in
          uses := { block = id; instruction = i; path = List.rev path; variable; definitions } :: !uses
      | Binop (_, left, right) -> collect i ("left" :: path) left; collect i ("right" :: path) right
    in
    let b = StringMap.find id graph in
    List.iteri (fun i ins -> match ins with
      | Eval expr -> collect i [] expr
      | Assign (name, expr) -> collect i [] expr; state := replace name (Assignment (id, i)) !state) b.instructions) ids;
  { blocks = results; uses = List.rev !uses }

let program_of_json json =
  let open Yojson.Basic.Util in
  let field key value = member key value in
  let rec expr j =
    match field "kind" j |> to_string with
    | "const" -> Const (field "value" j |> to_int)
    | "var" -> Var (field "name" j |> to_string)
    | "add" | "sub" | "mul" as op ->
        let op = match op with "add" -> Add | "sub" -> Sub | _ -> Mul in
        Binop (op, expr (field "left" j), expr (field "right" j))
    | kind -> invalid_arg ("unknown expression kind: " ^ kind)
  in
  let instruction j = match field "kind" j |> to_string with
    | "assign" -> Assign (field "target" j |> to_string, expr (field "expr" j))
    | "eval" -> Eval (expr (field "expr" j))
    | kind -> invalid_arg ("unknown instruction kind: " ^ kind)
  in
  let block j : block = {
    id = field "id" j |> to_string;
    instructions = field "instructions" j |> to_list |> List.map instruction;
    successors = field "successors" j |> to_list |> List.map to_string;
  } in
  { entry = field "entry" json |> to_string;
    parameters = field "parameters" json |> to_list |> List.map to_string;
    blocks = field "blocks" json |> to_list |> List.map block }

let report_to_json (report : report) =
  let definition = function
    | Parameter name -> `Assoc ["kind", `String "parameter"; "name", `String name]
    | Assignment (block, instruction) -> `Assoc ["kind", `String "assignment"; "block", `String block; "instruction", `Int instruction]
  in
  let definitions ds = `List (List.map definition ds) in
  let block (b : block_result) = `Assoc ["block", `String b.block; "in", definitions b.incoming; "out", definitions b.outgoing] in
  let use (u : use) = `Assoc ["block", `String u.block; "instruction", `Int u.instruction; "path", `List (List.map (fun s -> `String s) u.path); "variable", `String u.variable; "definitions", definitions u.definitions] in
  `Assoc ["blocks", `List (List.map block report.blocks); "uses", `List (List.map use report.uses)]
