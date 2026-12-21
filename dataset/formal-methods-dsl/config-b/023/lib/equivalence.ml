module Strings = Set.Make (String)

type automaton = {
  alphabet : Strings.t;
  initial : string;
  accepting : Strings.t;
  transitions : ((string * string), string) Hashtbl.t;
}

exception Invalid_input of string

let fail file field message =
  raise (Invalid_input (Printf.sprintf "%s: %s: %s" file field message))

let load file json =
  let fields =
    match json with
    | `Assoc fields -> fields
    | _ -> fail file "$" "atteso un oggetto JSON"
  in
  let keys = Hashtbl.create 8 in
  List.iter (fun (key, _) ->
    if Hashtbl.mem keys key then fail file key "campo duplicato";
    Hashtbl.add keys key ()) fields;
  let get field =
    match List.assoc_opt field fields with
    | Some value -> value
    | None -> fail file field "campo obbligatorio assente"
  in
  let string field = function
    | `String value -> value
    | _ -> fail file field "attesa una stringa"
  in
  let array field = function
    | `List values -> values
    | _ -> fail file field "atteso un array"
  in
  let strings field =
    array field (get field)
    |> List.mapi (fun i value ->
         string (Printf.sprintf "%s[%d]" field i) value)
  in
  let states =
    List.fold_left (fun states (i, state) ->
      if Strings.mem state states then
        fail file (Printf.sprintf "states[%d]" i) "nome di stato duplicato";
      Strings.add state states)
      Strings.empty
      (List.mapi (fun i state -> i, state) (strings "states"))
  in
  let alphabet =
    List.fold_left (fun set symbol -> Strings.add symbol set)
      Strings.empty (strings "alphabet")
  in
  let require_state field state =
    if not (Strings.mem state states) then
      fail file field (Printf.sprintf "stato non dichiarato: %S" state)
  in
  let initial = string "initial" (get "initial") in
  require_state "initial" initial;
  let accepting =
    List.fold_left (fun set (i, state) ->
      require_state (Printf.sprintf "accepting[%d]" i) state;
      Strings.add state set)
      Strings.empty
      (List.mapi (fun i state -> i, state) (strings "accepting"))
  in
  let transitions = Hashtbl.create 32 in
  array "transitions" (get "transitions")
  |> List.iteri (fun i value ->
       let base = Printf.sprintf "transitions[%d]" i in
       let entries = match value with
         | `Assoc entries -> entries
         | _ -> fail file base "atteso un oggetto"
       in
       let seen = Hashtbl.create 3 in
       List.iter (fun (key, _) ->
         if Hashtbl.mem seen key then
           fail file (base ^ "." ^ key) "campo duplicato";
         Hashtbl.add seen key ()) entries;
       let member key =
         let field = base ^ "." ^ key in
         match List.assoc_opt key entries with
         | Some value -> string field value
         | None -> fail file field "campo obbligatorio assente"
       in
       let source = member "from" in
       let symbol = member "symbol" in
       let target = member "to" in
       require_state (base ^ ".from") source;
       require_state (base ^ ".to") target;
       if not (Strings.mem symbol alphabet) then
         fail file (base ^ ".symbol")
           (Printf.sprintf "simbolo non dichiarato: %S" symbol);
       if Hashtbl.mem transitions (source, symbol) then
         fail file base
           (Printf.sprintf "transizione duplicata per (%S, %S)" source symbol);
       Hashtbl.add transitions (source, symbol) target);
  { alphabet; initial; accepting; transitions }

(* None è il pozzo: non può collidere con alcun nome dichiarato. *)
let step automaton state symbol =
  match state with
  | None -> None
  | Some state -> Hashtbl.find_opt automaton.transitions (state, symbol)

let accepts automaton = function
  | None -> false
  | Some state -> Strings.mem state automaton.accepting

type node = {
  left : string option;
  right : string option;
  parent : node option;
  via : string option;
}

let state_json = function None -> `Null | Some state -> `String state

let witness a b node =
  let rec trace node word left_path right_path =
    let left_path = state_json node.left :: left_path in
    let right_path = state_json node.right :: right_path in
    match node.parent, node.via with
    | Some parent, Some symbol ->
        trace parent (`String symbol :: word) left_path right_path
    | None, None -> word, left_path, right_path
    | _ -> assert false
  in
  let word, left_path, right_path = trace node [] [] [] in
  `Assoc [
    "equivalent", `Bool false;
    "word", `List word;
    "left_path", `List left_path;
    "right_path", `List right_path;
    "left_accepts", `Bool (accepts a node.left);
    "right_accepts", `Bool (accepts b node.right);
  ]

let compare_automata a b =
  let alphabet = Strings.elements (Strings.union a.alphabet b.alphabet) in
  let queue = Queue.create () in
  let visited = Hashtbl.create 64 in
  let enqueue node =
    let pair = node.left, node.right in
    if not (Hashtbl.mem visited pair) then begin
      Hashtbl.add visited pair ();
      Queue.add node queue
    end
  in
  enqueue { left = Some a.initial; right = Some b.initial;
            parent = None; via = None };
  let answer = ref None in
  while !answer = None && not (Queue.is_empty queue) do
    let node = Queue.take queue in
    if accepts a node.left <> accepts b node.right then
      answer := Some (witness a b node)
    else
      List.iter (fun symbol ->
        enqueue {
          left = step a node.left symbol;
          right = step b node.right symbol;
          parent = Some node;
          via = Some symbol;
        }) alphabet
  done;
  match !answer with
  | Some result -> result
  | None -> `Assoc ["equivalent", `Bool true]

let compare_json_named ~left_name ~right_name left right =
  try
    let a = load left_name left in
    let b = load right_name right in
    Ok (compare_automata a b)
  with Invalid_input message -> Error message

let compare_json left right =
  compare_json_named ~left_name:"left" ~right_name:"right" left right
