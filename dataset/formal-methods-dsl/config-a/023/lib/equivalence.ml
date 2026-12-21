module Strings = Set.Make (String)

exception Invalid_input of string

type automaton = {
  states : string array;
  alphabet : Strings.t;
  initial : int;
  accepting : bool array;
  transitions : ((int * string), int) Hashtbl.t;
}

let fail source field message =
  raise (Invalid_input (Printf.sprintf "%s: %s: %s" source field message))

let object_fields source field = function
  | `Assoc fields -> fields
  | _ -> fail source field "expected an object"

let required source fields key =
  match List.filter (fun (name, _) -> name = key) fields with
  | [(_, value)] -> value
  | [] -> fail source key "missing field"
  | _ -> fail source key "duplicate field"

let string source field = function
  | `String value -> value
  | _ -> fail source field "expected a string"

let array source field = function
  | `List values -> values
  | _ -> fail source field "expected an array"

let string_array source field value =
  array source field value
  |> List.mapi (fun i value ->
         string source (Printf.sprintf "%s[%d]" field i) value)

let parse source json =
  let fields = object_fields source "$" json in
  let names = string_array source "states" (required source fields "states") in
  let states = Array.of_list names in
  let indices = Hashtbl.create (Array.length states) in
  Array.iteri
    (fun i name ->
      if Hashtbl.mem indices name then
        fail source (Printf.sprintf "states[%d]" i)
          (Printf.sprintf "duplicate state %S" name);
      Hashtbl.add indices name i)
    states;
  let lookup field name =
    match Hashtbl.find_opt indices name with
    | Some index -> index
    | None -> fail source field (Printf.sprintf "undeclared state %S" name)
  in
  let alphabet =
    string_array source "alphabet" (required source fields "alphabet")
    |> List.fold_left (fun set symbol -> Strings.add symbol set) Strings.empty
  in
  let initial =
    required source fields "initial"
    |> string source "initial"
    |> lookup "initial"
  in
  let accepting = Array.make (Array.length states) false in
  let accepting_names =
    string_array source "accepting" (required source fields "accepting")
  in
  List.iteri
    (fun i name ->
      let index = lookup (Printf.sprintf "accepting[%d]" i) name in
      accepting.(index) <- true)
    accepting_names;
  let rows = array source "transitions" (required source fields "transitions") in
  let transitions = Hashtbl.create (List.length rows) in
  List.iteri
    (fun i row ->
      let base = Printf.sprintf "transitions[%d]" i in
      let row_fields = object_fields source base row in
      let get key =
        let path = base ^ "." ^ key in
        let value =
          match List.filter (fun (name, _) -> name = key) row_fields with
          | [(_, value)] -> value
          | [] -> fail source path "missing field"
          | _ -> fail source path "duplicate field"
        in
        string source path value
      in
      let from_name = get "from" in
      let from_state = lookup (base ^ ".from") from_name in
      let symbol = get "symbol" in
      if not (Strings.mem symbol alphabet) then
        fail source (base ^ ".symbol")
          (Printf.sprintf "undeclared symbol %S" symbol);
      let to_state = lookup (base ^ ".to") (get "to") in
      let key = (from_state, symbol) in
      if Hashtbl.mem transitions key then
        fail source base
          (Printf.sprintf "duplicate transition for state %S and symbol %S"
             from_name symbol);
      Hashtbl.add transitions key to_state)
    rows;
  { states; alphabet; initial; accepting; transitions }

(* The index immediately after the declared states denotes the implicit sink. *)
let sink automaton = Array.length automaton.states

let step automaton state symbol =
  if state = sink automaton then state
  else
    match Hashtbl.find_opt automaton.transitions (state, symbol) with
    | Some target -> target
    | None -> sink automaton

let accepts automaton state =
  state <> sink automaton && automaton.accepting.(state)

let json_state automaton state =
  if state = sink automaton then `Null else `String automaton.states.(state)

let run automaton word =
  let rec loop state reversed_path = function
    | [] ->
        (`List (List.rev reversed_path), accepts automaton state)
    | symbol :: rest ->
        let target = step automaton state symbol in
        loop target (json_state automaton target :: reversed_path) rest
  in
  loop automaton.initial [json_state automaton automaton.initial] word

let compare_automata left right =
  let alphabet = Strings.elements (Strings.union left.alphabet right.alphabet) in
  let start = (left.initial, right.initial) in
  (* Each discovered pair stores its first predecessor. FIFO traversal and
     sorted symbols make this the shortest, lexicographically first word. *)
  let predecessors = Hashtbl.create 128 in
  let pending = Queue.create () in
  Hashtbl.add predecessors start None;
  Queue.add start pending;
  let witness = ref None in
  while !witness = None && not (Queue.is_empty pending) do
    let ((l, r) as pair) = Queue.take pending in
    if accepts left l <> accepts right r then witness := Some pair
    else
      List.iter
        (fun symbol ->
          let next = (step left l symbol, step right r symbol) in
          if not (Hashtbl.mem predecessors next) then begin
            Hashtbl.add predecessors next (Some (pair, symbol));
            Queue.add next pending
          end)
        alphabet
  done;
  match !witness with
  | None -> `Assoc [("equivalent", `Bool true)]
  | Some final_pair ->
      let rec recover pair word =
        match Hashtbl.find predecessors pair with
        | None -> word
        | Some (previous, symbol) -> recover previous (symbol :: word)
      in
      let word = recover final_pair [] in
      let left_path, left_accepts = run left word in
      let right_path, right_accepts = run right word in
      `Assoc [
        ("equivalent", `Bool false);
        ("word", `List (List.map (fun symbol -> `String symbol) word));
        ("left_path", left_path);
        ("right_path", right_path);
        ("left_accepts", `Bool left_accepts);
        ("right_accepts", `Bool right_accepts)
      ]

let compare_json_named ~left_name ~right_name left_json right_json =
  try
    let left = parse left_name left_json in
    let right = parse right_name right_json in
    Ok (compare_automata left right)
  with Invalid_input message -> Error message

let compare_json left right =
  compare_json_named ~left_name:"left" ~right_name:"right" left right
