module StringSet = Set.Make (String)
module StringMap = Map.Make (String)

type instruction = {
  id : string;
  uses : StringSet.t;
  dst : string option;
}

type block = {
  id : string;
  succ : string list;
  instructions : instruction list;
  use_set : StringSet.t;
  def_set : StringSet.t;
}

type flow = { live_in : StringSet.t; live_out : StringSet.t }

let invalid message = invalid_arg ("Liveness: " ^ message)

let field name = function
  | `Assoc fields ->
      (match List.assoc_opt name fields with
       | Some value -> value
       | None -> invalid ("campo mancante: " ^ name))
  | _ -> invalid "atteso un oggetto JSON"

let string = function
  | `String value -> value
  | _ -> invalid "attesa una stringa"

let list = function
  | `List values -> values
  | _ -> invalid "attesa una lista"

let strings json = List.map string (list json)
let set_of_strings values =
  List.fold_left (fun set value -> StringSet.add value set) StringSet.empty values

let parse_instruction json =
  let id = string (field "id" json) in
  let uses = set_of_strings (strings (field "uses" json)) in
  let dst =
    match string (field "kind" json) with
    | "assign" -> Some (string (field "dst" json))
    | "observe" -> None
    | kind -> invalid ("tipo di istruzione sconosciuto: " ^ kind)
  in
  { id; uses; dst }

let parse_block json =
  let id = string (field "id" json) in
  let succ = strings (field "succ" json) in
  let instructions = List.map parse_instruction (list (field "instructions" json)) in
  let use_set, def_set =
    List.fold_left
      (fun (use_set, def_set) instruction ->
        let use_set =
          StringSet.union use_set (StringSet.diff instruction.uses def_set)
        in
        let def_set =
          match instruction.dst with
          | None -> def_set
          | Some dst -> StringSet.add dst def_set
        in
        (use_set, def_set))
      (StringSet.empty, StringSet.empty) instructions
  in
  { id; succ; instructions; use_set; def_set }

let json_set set =
  `List (List.map (fun value -> `String value) (StringSet.elements set))

let analyze json =
  let entry = string (field "entry" json) in
  let blocks = List.map parse_block (list (field "blocks" json)) in
  let block_map =
    List.fold_left
      (fun map (block : block) ->
        if StringMap.mem block.id map then invalid ("blocco duplicato: " ^ block.id);
        StringMap.add block.id block map)
      StringMap.empty blocks
  in
  if not (StringMap.mem entry block_map) then invalid ("entry inesistente: " ^ entry);
  let _ =
    List.fold_left
      (fun seen (block : block) ->
        List.iter
          (fun successor ->
            if not (StringMap.mem successor block_map) then
              invalid ("successore inesistente: " ^ successor))
          block.succ;
        List.fold_left
          (fun seen (instruction : instruction) ->
            if StringSet.mem instruction.id seen then
              invalid ("istruzione duplicata: " ^ instruction.id);
            StringSet.add instruction.id seen)
          seen block.instructions)
      StringSet.empty blocks
  in
  let empty_flow = { live_in = StringSet.empty; live_out = StringSet.empty } in
  let flows = ref (StringMap.map (fun _ -> empty_flow) block_map) in
  let changed = ref true in
  while !changed do
    changed := false;
    StringMap.iter
      (fun id (block : block) ->
        let live_out =
          List.fold_left
            (fun result successor ->
              let successor_flow = StringMap.find successor !flows in
              StringSet.union result successor_flow.live_in)
            StringSet.empty block.succ
        in
        let live_in =
          StringSet.union block.use_set (StringSet.diff live_out block.def_set)
        in
        let old = StringMap.find id !flows in
        if not (StringSet.equal old.live_in live_in &&
                StringSet.equal old.live_out live_out) then begin
          flows := StringMap.add id { live_in; live_out } !flows;
          changed := true
        end)
      block_map
  done;
  let instruction_results = ref [] in
  let dead = ref StringSet.empty in
  let block_results =
    StringMap.bindings block_map
    |> List.map (fun (id, (block : block)) ->
      let flow = StringMap.find id !flows in
      let _ =
        List.fold_left
          (fun live_after (instruction : instruction) ->
            let live_before =
              match instruction.dst with
              | None -> StringSet.union instruction.uses live_after
              | Some dst ->
                  if not (StringSet.mem dst live_after) then
                    dead := StringSet.add instruction.id !dead;
                  StringSet.union instruction.uses (StringSet.remove dst live_after)
            in
            let result =
              `Assoc [
                ("id", `String instruction.id);
                ("live_before", json_set live_before);
                ("live_after", json_set live_after)
              ]
            in
            instruction_results := (instruction.id, result) :: !instruction_results;
            live_before)
          flow.live_out (List.rev block.instructions)
      in
      `Assoc [
        ("id", `String id);
        ("USE", json_set block.use_set);
        ("DEF", json_set block.def_set);
        ("IN", json_set flow.live_in);
        ("OUT", json_set flow.live_out)
      ])
  in
  let instructions =
    List.sort (fun (a, _) (b, _) -> String.compare a b) !instruction_results
    |> List.map snd
  in
  `Assoc [
    ("blocks", `List block_results);
    ("instructions", `List instructions);
    ("dead_assignments", json_set !dead)
  ]
