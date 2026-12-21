module S = Set.Make (String)
module M = Map.Make (String)

type instruction = {
  id : string;
  dst : string option;
  uses : S.t;
}

type block = {
  id : string;
  succ : string list;
  instructions : instruction list;
  use_set : S.t;
  def_set : S.t;
  mutable live_in : S.t;
  mutable live_out : S.t;
}

let fail message = invalid_arg ("Liveness: " ^ message)

let object_fields = function
  | `Assoc fields -> fields
  | _ -> fail "atteso un oggetto JSON"

let field name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail ("campo mancante: " ^ name)

let string = function
  | `String value -> value
  | _ -> fail "attesa una stringa"

let array = function
  | `List values -> values
  | _ -> fail "atteso un array"

let strings json = List.map string (array json)
let string_set json = S.of_list (strings json)

let parse_instruction json : instruction =
  let fields = object_fields json in
  let id = string (field "id" fields) in
  let uses = string_set (field "uses" fields) in
  let dst =
    match string (field "kind" fields) with
    | "assign" -> Some (string (field "dst" fields))
    | "observe" -> None
    | kind -> fail ("kind sconosciuto: " ^ kind)
  in
  { id; dst; uses }

let parse_block json : block =
  let fields = object_fields json in
  let id = string (field "id" fields) in
  let succ = strings (field "succ" fields) in
  let instructions =
    List.map parse_instruction (array (field "instructions" fields))
  in
  let use_set, def_set =
    List.fold_left
      (fun (used, defined) (instruction : instruction) ->
        let used = S.union used (S.diff instruction.uses defined) in
        let defined =
          match instruction.dst with
          | None -> defined
          | Some name -> S.add name defined
        in
        used, defined)
      (S.empty, S.empty) instructions
  in
  { id; succ; instructions; use_set; def_set;
    live_in = S.empty; live_out = S.empty }

let json_set set =
  `List (List.map (fun name -> `String name) (S.elements set))

let analyze (json : Yojson.Basic.t) : Yojson.Basic.t =
  let fields = object_fields json in
  let entry = string (field "entry" fields) in
  let parsed = List.map parse_block (array (field "blocks" fields)) in
  let blocks =
    List.fold_left
      (fun map (block : block) ->
        if M.mem block.id map then
          fail ("identificatore di blocco duplicato: " ^ block.id);
        M.add block.id block map)
      M.empty parsed
  in
  if not (M.mem entry blocks) then
    fail ("blocco iniziale inesistente: " ^ entry);
  let instruction_ids = ref S.empty in
  M.iter
    (fun _ (block : block) ->
      List.iter
        (fun successor ->
          if not (M.mem successor blocks) then
            fail ("successore inesistente: " ^ successor))
        block.succ;
      List.iter
        (fun (instruction : instruction) ->
          if S.mem instruction.id !instruction_ids then
            fail ("identificatore di istruzione duplicato: " ^ instruction.id);
          instruction_ids := S.add instruction.id !instruction_ids)
        block.instructions)
    blocks;
  (* Iterazione monotona dal fondo del reticolo, su tutti i blocchi. *)
  let changed = ref true in
  while !changed do
    changed := false;
    M.iter
      (fun _ (block : block) ->
        let live_out =
          List.fold_left
            (fun result successor ->
              S.union result (M.find successor blocks).live_in)
            S.empty block.succ
        in
        let live_in =
          S.union block.use_set (S.diff live_out block.def_set)
        in
        if not (S.equal live_in block.live_in)
           || not (S.equal live_out block.live_out) then begin
          changed := true;
          block.live_in <- live_in;
          block.live_out <- live_out
        end)
      blocks
  done;
  let instruction_results = ref [] in
  let dead_assignments = ref S.empty in
  M.iter
    (fun _ (block : block) ->
      let live = ref block.live_out in
      List.iter
        (fun (instruction : instruction) ->
          let live_after = !live in
          let surviving =
            match instruction.dst with
            | None -> live_after
            | Some name ->
                if not (S.mem name live_after) then
                  dead_assignments := S.add instruction.id !dead_assignments;
                S.remove name live_after
          in
          let live_before = S.union instruction.uses surviving in
          let result =
            `Assoc [
              "id", `String instruction.id;
              "live_before", json_set live_before;
              "live_after", json_set live_after
            ]
          in
          instruction_results :=
            (instruction.id, result) :: !instruction_results;
          live := live_before)
        (List.rev block.instructions))
    blocks;
  let block_results =
    List.map
      (fun (_, (block : block)) ->
        `Assoc [
          "id", `String block.id;
          "USE", json_set block.use_set;
          "DEF", json_set block.def_set;
          "IN", json_set block.live_in;
          "OUT", json_set block.live_out
        ])
      (M.bindings blocks)
  in
  let instruction_results =
    List.map snd
      (List.sort
         (fun (a, _) (b, _) -> String.compare a b)
         !instruction_results)
  in
  `Assoc [
    "blocks", `List block_results;
    "instructions", `List instruction_results;
    "dead_assignments", json_set !dead_assignments
  ]
