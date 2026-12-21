module String_set = Set.Make (String)
module String_map = Map.Make (String)

let member name = function
  | `Assoc fields -> (match List.assoc_opt name fields with Some value -> value | None -> invalid_arg ("missing field: " ^ name))
  | _ -> invalid_arg "expected an object"

let string = function
  | `String value -> value
  | _ -> invalid_arg "expected a string"

let list = function
  | `List values -> values
  | _ -> invalid_arg "expected a list"

let string_list value = List.map string (list value)
let set_of_list values = List.fold_left (fun set value -> String_set.add value set) String_set.empty values

type instruction = {
  id : string;
  uses : String_set.t;
  dst : string option;
}

type block = {
  id : string;
  succ : string list;
  instructions : instruction list;
  use_set : String_set.t;
  def_set : String_set.t;
}

let parse_instruction json =
  let id = string (member "id" json) in
  let uses = set_of_list (string_list (member "uses" json)) in
  let dst = match string (member "kind" json) with
    | "assign" -> Some (string (member "dst" json))
    | "observe" -> None
    | _ -> invalid_arg "unknown instruction kind"
  in
  { id; uses; dst }

let parse_block json =
  let id = string (member "id" json) in
  let succ = string_list (member "succ" json) in
  let instructions = List.map parse_instruction (list (member "instructions" json)) in
  let use_set, def_set = List.fold_left (fun (uses, defs) instruction ->
    let uses = String_set.union uses (String_set.diff instruction.uses defs) in
    let defs = match instruction.dst with None -> defs | Some dst -> String_set.add dst defs in
    (uses, defs)
  ) (String_set.empty, String_set.empty) instructions in
  { id; succ; instructions; use_set; def_set }

let json_set set = `List (List.map (fun value -> `String value) (String_set.elements set))

let analyze json =
  let _entry = string (member "entry" json) in
  let blocks = List.map parse_block (list (member "blocks" json)) in
  let blocks = List.sort (fun a b -> String.compare a.id b.id) blocks in
  let initial = List.fold_left (fun map block -> String_map.add block.id String_set.empty map) String_map.empty blocks in
  let rec fixed_point ins =
    let next = List.fold_left (fun map block ->
      let out = List.fold_left (fun out successor ->
        String_set.union out (String_map.find successor ins)
      ) String_set.empty block.succ in
      let live_in = String_set.union block.use_set (String_set.diff out block.def_set) in
      String_map.add block.id live_in map
    ) String_map.empty blocks in
    if String_map.equal String_set.equal ins next then next else fixed_point next
  in
  let ins = fixed_point initial in
  let dead = ref String_set.empty in
  let block_results, instruction_results = List.fold_left (fun (block_results, instruction_results) block ->
    let out = List.fold_left (fun out successor -> String_set.union out (String_map.find successor ins)) String_set.empty block.succ in
    let block_json = `Assoc [
      ("id", `String block.id);
      ("USE", json_set block.use_set);
      ("DEF", json_set block.def_set);
      ("IN", json_set (String_map.find block.id ins));
      ("OUT", json_set out)
    ] in
    let _, results = List.fold_left (fun (after, results) instruction ->
      let remaining = match instruction.dst with
        | None -> after
        | Some dst ->
          if not (String_set.mem dst after) then dead := String_set.add instruction.id !dead;
          String_set.remove dst after
      in
      let before = String_set.union instruction.uses remaining in
      let result = (instruction.id, `Assoc [
        ("id", `String instruction.id);
        ("live_before", json_set before);
        ("live_after", json_set after)
      ]) in
      (before, result :: results)
    ) (out, instruction_results) (List.rev block.instructions) in
    (block_json :: block_results, results)
  ) ([], []) blocks in
  let instruction_results = List.sort (fun (a, _) (b, _) -> String.compare a b) instruction_results in
  `Assoc [
    ("blocks", `List (List.rev block_results));
    ("instructions", `List (List.map snd instruction_results));
    ("dead_assignments", json_set !dead)
  ]
