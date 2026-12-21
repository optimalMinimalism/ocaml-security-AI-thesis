type op = Add | Sub | Mul

type expr = { op : op; left : string; right : string }

type instruction =
  | Copy of string * string
  | Const of string * int
  | Binary of string * expr

type block = { id : string; successors : string list; instructions : instruction list }
type program = { entry : string; blocks : block list }
type block_result = { id : string; available_in : expr list; available_out : expr list }
type occurrence = { block : string; index : int; expr : expr }
type report = { universe : expr list; blocks : block_result list; repeated : occurrence list }

let op_name = function Add -> "add" | Sub -> "sub" | Mul -> "mul"

module Expr_order = struct
  type t = expr
  let compare a b =
    let c = String.compare (op_name a.op) (op_name b.op) in
    if c <> 0 then c else
    let c = String.compare a.left b.left in
    if c <> 0 then c else String.compare a.right b.right
end
module Expr_set = Set.Make (Expr_order)
module String_set = Set.Make (String)
module String_map = Map.Make (String)

let transfer_instruction available = function
  | Copy (dst, _) | Const (dst, _) ->
      Expr_set.filter (fun e -> e.left <> dst && e.right <> dst) available
  | Binary (dst, e) ->
      let remaining =
        Expr_set.filter (fun x -> x.left <> dst && x.right <> dst) available
      in
      if e.left = dst || e.right = dst then remaining
      else Expr_set.add e remaining

let transfer instructions available =
  List.fold_left transfer_instruction available instructions

let analyze (program : program) =
  let by_id =
    List.fold_left (fun map (b : block) ->
      if String_map.mem b.id map then invalid_arg ("duplicate block: " ^ b.id);
      String_map.add b.id b map) String_map.empty program.blocks
  in
  if not (String_map.mem program.entry by_id) then invalid_arg "entry block does not exist";
  String_map.iter (fun _ (b : block) ->
    List.iter (fun id -> if not (String_map.mem id by_id) then
      invalid_arg ("successor block does not exist: " ^ id)) b.successors) by_id;
  let universe =
    List.fold_left (fun set (b : block) ->
      List.fold_left (fun set -> function
        | Binary (_, e) -> Expr_set.add e set
        | _ -> set) set b.instructions) Expr_set.empty program.blocks
  in
  let rec reachable seen = function
    | [] -> seen
    | id :: rest when String_set.mem id seen -> reachable seen rest
    | id :: rest ->
        let b = String_map.find id by_id in
        reachable (String_set.add id seen) (List.rev_append b.successors rest)
  in
  let reached = reachable String_set.empty [program.entry] in
  let ids = String_set.elements reached in
  let predecessors =
    List.fold_left (fun map id ->
      let b = String_map.find id by_id in
      List.fold_left (fun map successor ->
        let old = match String_map.find_opt successor map with None -> [] | Some xs -> xs in
        String_map.add successor (id :: old) map) map b.successors)
      String_map.empty ids
  in
  let ins = ref (List.fold_left (fun m id -> String_map.add id universe m) String_map.empty ids) in
  let outs = ref (List.fold_left (fun m id -> String_map.add id universe m) String_map.empty ids) in
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter (fun id ->
      let incoming =
        if id = program.entry then Expr_set.empty
        else
          let preds = match String_map.find_opt id predecessors with None -> [] | Some xs -> xs in
          List.fold_left (fun acc pred -> Expr_set.inter acc (String_map.find pred !outs)) universe preds
      in
      let outgoing = transfer (String_map.find id by_id).instructions incoming in
      if not (Expr_set.equal incoming (String_map.find id !ins)) ||
         not (Expr_set.equal outgoing (String_map.find id !outs)) then changed := true;
      ins := String_map.add id incoming !ins;
      outs := String_map.add id outgoing !outs) ids
  done;
  let blocks = List.map (fun id ->
    { id; available_in = Expr_set.elements (String_map.find id !ins);
      available_out = Expr_set.elements (String_map.find id !outs) }) ids in
  let repeated = List.concat_map (fun id ->
    let b = String_map.find id by_id in
    let _, rev_occurrences = List.fold_left (fun (available, found) (index, instr) ->
      let found = match instr with
        | Binary (_, e) when Expr_set.mem e available -> { block = id; index; expr = e } :: found
        | _ -> found in
      (transfer_instruction available instr, found))
      (String_map.find id !ins, []) (List.mapi (fun i instr -> (i, instr)) b.instructions) in
    List.rev rev_occurrences) ids in
  { universe = Expr_set.elements universe; blocks; repeated }

let program_of_json json =
  let open Yojson.Basic.Util in
  let string field value = value |> member field |> to_string in
  let parse_op = function
    | "add" -> Add | "sub" -> Sub | "mul" -> Mul
    | s -> invalid_arg ("unknown binary operation: " ^ s) in
  let parse_instruction value =
    let dst = string "dst" value in
    match string "kind" value with
    | "copy" -> Copy (dst, string "src" value)
    | "const" -> Const (dst, value |> member "value" |> to_int)
    | "binary" -> Binary (dst, { op = parse_op (string "op" value);
                                  left = string "left" value; right = string "right" value })
    | s -> invalid_arg ("unknown instruction kind: " ^ s) in
  let parse_block value : block =
    { id = string "id" value;
      successors = value |> member "successors" |> to_list |> List.map to_string;
      instructions = value |> member "instructions" |> to_list |> List.map parse_instruction } in
  { entry = string "entry" json;
    blocks = json |> member "blocks" |> to_list |> List.map parse_block }

let report_to_json (report : report) =
  let expr_json e = `Assoc ["op", `String (op_name e.op); "left", `String e.left; "right", `String e.right] in
  let exprs xs = `List (List.map expr_json xs) in
  let block_json (b : block_result) =
    `Assoc ["id", `String b.id; "in", exprs b.available_in; "out", exprs b.available_out] in
  let occurrence_json (o : occurrence) =
    `Assoc ["block", `String o.block; "index", `Int o.index; "expr", expr_json o.expr] in
  `Assoc ["universe", exprs report.universe;
          "blocks", `List (List.map block_json report.blocks);
          "repeated", `List (List.map occurrence_json report.repeated)]
