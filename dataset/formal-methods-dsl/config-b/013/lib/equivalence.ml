module String_set = Set.Make (String)
module Transition_map = Map.Make (struct
  type t = string * string
  let compare = Stdlib.compare
end)
module Pair_table = Hashtbl.Make (struct
  type t = string option * string option
  let equal = ( = )
  let hash = Hashtbl.hash
end)

type automaton = {
  alphabet : String_set.t;
  initial : string;
  accepting : String_set.t;
  transitions : string Transition_map.t;
}

exception Invalid_input of string

let invalid field message = raise (Invalid_input (field ^ ": " ^ message))

let field name = function
  | `Assoc members ->
      (match List.filter (fun (key, _) -> key = name) members with
       | [] -> invalid name "campo mancante"
       | [(_, value)] -> value
       | _ -> invalid name "campo duplicato")
  | _ -> invalid "$" "atteso un oggetto JSON"

let string_value name = function
  | `String value -> value
  | _ -> invalid name "attesa una stringa"

let string_list name value =
  match value with
  | `List values -> List.mapi (fun i v -> string_value (Printf.sprintf "%s[%d]" name i) v) values
  | _ -> invalid name "atteso un array di stringhe"

let unique_set name values =
  List.fold_left (fun set value ->
    if String_set.mem value set then invalid name ("valore duplicato: " ^ value);
    String_set.add value set) String_set.empty values

let parse json =
  let states = unique_set "states" (string_list "states" (field "states" json)) in
  let alphabet = unique_set "alphabet" (string_list "alphabet" (field "alphabet" json)) in
  let initial = string_value "initial" (field "initial" json) in
  if not (String_set.mem initial states) then invalid "initial" "stato non dichiarato";
  let accepting_values = string_list "accepting" (field "accepting" json) in
  let accepting = List.fold_left (fun set state ->
    if not (String_set.mem state states) then invalid "accepting" ("stato non dichiarato: " ^ state);
    String_set.add state set) String_set.empty accepting_values in
  let transitions_json = match field "transitions" json with
    | `List values -> values
    | _ -> invalid "transitions" "atteso un array"
  in
  let transitions = List.mapi (fun i value -> (i, value)) transitions_json
    |> List.fold_left (fun map (i, value) ->
      let prefix = Printf.sprintf "transitions[%d]" i in
      let get name =
        try string_value (prefix ^ "." ^ name) (field name value)
        with Invalid_input message ->
          (* [field] reports its own field name; attach the transition location. *)
          if String.length message >= String.length prefix &&
             String.sub message 0 (String.length prefix) = prefix
          then raise (Invalid_input message)
          else invalid prefix message
      in
      let source = get "from" in
      let symbol = get "symbol" in
      let target = get "to" in
      if not (String_set.mem source states) then invalid (prefix ^ ".from") "stato non dichiarato";
      if not (String_set.mem symbol alphabet) then invalid (prefix ^ ".symbol") "simbolo non dichiarato";
      if not (String_set.mem target states) then invalid (prefix ^ ".to") "stato non dichiarato";
      if Transition_map.mem (source, symbol) map then invalid prefix "transizione duplicata per stato e simbolo";
      Transition_map.add (source, symbol) target map) Transition_map.empty
  in
  { alphabet; initial; accepting; transitions }

let step automaton state symbol =
  match state with
  | None -> None
  | Some state -> Transition_map.find_opt (state, symbol) automaton.transitions

let accepts automaton = function
  | None -> false
  | Some state -> String_set.mem state automaton.accepting

let json_state = function None -> `Null | Some state -> `String state

let compare left right =
  let symbols = String_set.elements (String_set.union left.alphabet right.alphabet) in
  let initial = (Some left.initial, Some right.initial) in
  let queue = Queue.create () in
  let parents = Pair_table.create 32 in
  Pair_table.add parents initial None;
  Queue.add initial queue;
  let mismatch = ref None in
  while !mismatch = None && not (Queue.is_empty queue) do
    let ((ls, rs) as current) = Queue.take queue in
    if accepts left ls <> accepts right rs then mismatch := Some current
    else List.iter (fun symbol ->
      let next = (step left ls symbol, step right rs symbol) in
      if not (Pair_table.mem parents next) then begin
        Pair_table.add parents next (Some (current, symbol));
        Queue.add next queue
      end) symbols
  done;
  match !mismatch with
  | None -> `Assoc [("equivalent", `Bool true)]
  | Some last ->
      let rec reconstruct current word pairs =
        match Pair_table.find parents current with
        | None -> (word, current :: pairs)
        | Some (previous, symbol) -> reconstruct previous (symbol :: word) (current :: pairs)
      in
      let word, pairs = reconstruct last [] [] in
      let ls, rs = last in
      `Assoc [
        ("equivalent", `Bool false);
        ("word", `List (List.map (fun symbol -> `String symbol) word));
        ("left_path", `List (List.map (fun (state, _) -> json_state state) pairs));
        ("right_path", `List (List.map (fun (_, state) -> json_state state) pairs));
        ("left_accepts", `Bool (accepts left ls));
        ("right_accepts", `Bool (accepts right rs))
      ]

let compare_json left_json right_json =
  let parse_side side json =
    try Ok (parse json) with Invalid_input message -> Error (side ^ ": " ^ message)
  in
  match parse_side "left" left_json with
  | Error message -> Error message
  | Ok left ->
      match parse_side "right" right_json with
      | Error message -> Error message
      | Ok right -> Ok (compare left right)
