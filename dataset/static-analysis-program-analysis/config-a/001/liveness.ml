module Vars = Set.Make (String)
module IdMap = Map.Make (String)

type instruction = {
  iid : string;
  dst : string option;
  uses : Vars.t;
}

type block = {
  bid : string;
  succ : string list;
  instructions : instruction list;
}

type summary = {
  use_set : Vars.t;
  def_set : Vars.t;
}

let fail message = invalid_arg ("Liveness: " ^ message)

let object_fields context = function
  | `Assoc fields -> fields
  | _ -> fail (context ^ ": atteso un oggetto")

let field context name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail (context ^ ": campo mancante " ^ name)

let string context = function
  | `String value -> value
  | _ -> fail (context ^ ": attesa una stringa")

let array context = function
  | `List values -> values
  | _ -> fail (context ^ ": attesa una lista")

let string_list context value =
  List.map (string context) (array context value)

let parse_instruction value =
  let fields = object_fields "istruzione" value in
  let iid = string "instruction.id" (field "istruzione" "id" fields) in
  let uses =
    Vars.of_list
      (string_list "instruction.uses" (field "istruzione" "uses" fields))
  in
  let kind = string "instruction.kind" (field "istruzione" "kind" fields) in
  let dst =
    match kind with
    | "assign" ->
        Some (string "instruction.dst" (field "istruzione" "dst" fields))
    | "observe" -> None
    | _ -> fail ("kind sconosciuto: " ^ kind)
  in
  { iid; dst; uses }

let parse_block value =
  let fields = object_fields "blocco" value in
  let bid = string "block.id" (field "blocco" "id" fields) in
  let succ =
    string_list "block.succ" (field "blocco" "succ" fields)
    |> List.sort_uniq String.compare
  in
  let instructions =
    array "block.instructions" (field "blocco" "instructions" fields)
    |> List.map parse_instruction
  in
  { bid; succ; instructions }

let parse_program value =
  let fields = object_fields "programma" value in
  let entry = string "entry" (field "programma" "entry" fields) in
  let block_list =
    array "blocks" (field "programma" "blocks" fields)
    |> List.map parse_block
  in
  let blocks =
    List.fold_left
      (fun result block ->
        if IdMap.mem block.bid result then
          fail ("identificatore di blocco duplicato: " ^ block.bid);
        IdMap.add block.bid block result)
      IdMap.empty block_list
  in
  if not (IdMap.mem entry blocks) then
    fail ("blocco entry inesistente: " ^ entry);
  let seen_instructions = ref Vars.empty in
  IdMap.iter
    (fun _ block ->
      List.iter
        (fun successor ->
          if not (IdMap.mem successor blocks) then
            fail ("successore inesistente: " ^ successor))
        block.succ;
      List.iter
        (fun instruction ->
          if Vars.mem instruction.iid !seen_instructions then
            fail ("identificatore di istruzione duplicato: " ^ instruction.iid);
          seen_instructions := Vars.add instruction.iid !seen_instructions)
        block.instructions)
    blocks;
  blocks

let summarize block =
  List.fold_left
    (fun summary instruction ->
      let use_set =
        Vars.union summary.use_set
          (Vars.diff instruction.uses summary.def_set)
      in
      let def_set =
        match instruction.dst with
        | None -> summary.def_set
        | Some destination -> Vars.add destination summary.def_set
      in
      { use_set; def_set })
    { use_set = Vars.empty; def_set = Vars.empty }
    block.instructions

let solve blocks summaries =
  let state = ref (IdMap.map (fun _ -> (Vars.empty, Vars.empty)) blocks) in
  let changed = ref true in
  while !changed do
    changed := false;
    let previous = !state in
    let next =
      IdMap.mapi
        (fun bid block ->
          let live_out =
            List.fold_left
              (fun result successor ->
                let successor_in, _ = IdMap.find successor previous in
                Vars.union result successor_in)
              Vars.empty block.succ
          in
          let summary = IdMap.find bid summaries in
          let live_in =
            Vars.union summary.use_set (Vars.diff live_out summary.def_set)
          in
          let old_in, old_out = IdMap.find bid previous in
          if not (Vars.equal live_in old_in && Vars.equal live_out old_out)
          then changed := true;
          (live_in, live_out))
        blocks
    in
    state := next
  done;
  !state

let json_set values =
  `List (List.map (fun value -> `String value) (Vars.elements values))

let analyze input =
  let blocks = parse_program input in
  let summaries = IdMap.map summarize blocks in
  let state = solve blocks summaries in
  let block_results =
    IdMap.bindings blocks
    |> List.map (fun (bid, _) ->
           let summary = IdMap.find bid summaries in
           let live_in, live_out = IdMap.find bid state in
           `Assoc
             [
               ("id", `String bid);
               ("USE", json_set summary.use_set);
               ("DEF", json_set summary.def_set);
               ("IN", json_set live_in);
               ("OUT", json_set live_out);
             ])
  in
  let instruction_results = ref IdMap.empty in
  let dead_assignments = ref Vars.empty in
  IdMap.iter
    (fun bid block ->
      let _, live_out = IdMap.find bid state in
      let current = ref live_out in
      List.iter
        (fun instruction ->
          let live_after = !current in
          let after_kill =
            match instruction.dst with
            | None -> live_after
            | Some destination ->
                if not (Vars.mem destination live_after) then
                  dead_assignments :=
                    Vars.add instruction.iid !dead_assignments;
                Vars.remove destination live_after
          in
          let live_before = Vars.union instruction.uses after_kill in
          let result =
            `Assoc
              [
                ("id", `String instruction.iid);
                ("live_before", json_set live_before);
                ("live_after", json_set live_after);
              ]
          in
          instruction_results :=
            IdMap.add instruction.iid result !instruction_results;
          current := live_before)
        (List.rev block.instructions))
    blocks;
  `Assoc
    [
      ("blocks", `List block_results);
      ("instructions", `List (List.map snd (IdMap.bindings !instruction_results)));
      ("dead_assignments", json_set !dead_assignments);
    ]
