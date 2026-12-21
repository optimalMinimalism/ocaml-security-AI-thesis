module String_set = Set.Make (String)

module Transition_key = struct
  type t = string * string
  let equal = ( = )
  let hash = Hashtbl.hash
end

module Transitions = Hashtbl.Make (Transition_key)

module Product_key = struct
  type t = string option * string option
  let equal = ( = )
  let hash = Hashtbl.hash
end

module Products = Hashtbl.Make (Product_key)

type automaton = {
  alphabet : String_set.t;
  initial : string;
  accepting : String_set.t;
  transitions : string Transitions.t;
}

exception Invalid of string

let invalid field message = raise (Invalid (field ^ ": " ^ message))

let member field = function
  | `Assoc members ->
      (match List.filter (fun (key, _) -> key = field) members with
       | [(_, value)] -> value
       | [] -> invalid field "campo mancante"
       | _ -> invalid field "campo ripetuto")
  | _ -> invalid "$" "atteso un oggetto JSON"

let string field = function
  | `String value -> value
  | _ -> invalid field "attesa una stringa"

let strings field json =
  match json with
  | `List values -> List.map (string field) values
  | _ -> invalid field "atteso un array di stringhe"

let distinct_set field values =
  List.fold_left
    (fun set value ->
      if String_set.mem value set then invalid field ("valore duplicato: " ^ value);
      String_set.add value set)
    String_set.empty values

let parse json =
  let states = distinct_set "states" (strings "states" (member "states" json)) in
  let alphabet = distinct_set "alphabet" (strings "alphabet" (member "alphabet" json)) in
  let initial = string "initial" (member "initial" json) in
  if not (String_set.mem initial states) then invalid "initial" "stato non dichiarato";
  let accepting = distinct_set "accepting" (strings "accepting" (member "accepting" json)) in
  String_set.iter
    (fun state -> if not (String_set.mem state states) then invalid "accepting" ("stato non dichiarato: " ^ state))
    accepting;
  let transitions = Transitions.create 32 in
  let entries = match member "transitions" json with
    | `List entries -> entries
    | _ -> invalid "transitions" "atteso un array"
  in
  List.iteri
    (fun index entry ->
      let prefix = Printf.sprintf "transitions[%d]" index in
      let get name =
        try string (prefix ^ "." ^ name) (member name entry)
        with Invalid message ->
          if String.length message >= String.length prefix &&
             String.sub message 0 (String.length prefix) = prefix
          then raise (Invalid message)
          else invalid (prefix ^ "." ^ name) message
      in
      let source = get "from" in
      let symbol = get "symbol" in
      let destination = get "to" in
      if not (String_set.mem source states) then invalid (prefix ^ ".from") "stato non dichiarato";
      if not (String_set.mem destination states) then invalid (prefix ^ ".to") "stato non dichiarato";
      if not (String_set.mem symbol alphabet) then invalid (prefix ^ ".symbol") "simbolo non dichiarato";
      if Transitions.mem transitions (source, symbol) then invalid prefix "coppia stato-simbolo duplicata";
      Transitions.add transitions (source, symbol) destination)
    entries;
  { alphabet; initial; accepting; transitions }

let step automaton state symbol =
  match state with
  | None -> None
  | Some state -> Transitions.find_opt automaton.transitions (state, symbol)

let accepts automaton = function
  | None -> false
  | Some state -> String_set.mem state automaton.accepting

let state_json = function None -> `Null | Some state -> `String state

let compare left right =
  let symbols = String_set.elements (String_set.union left.alphabet right.alphabet) in
  let start = (Some left.initial, Some right.initial) in
  let queue = Queue.create () in
  let parents = Products.create 32 in
  Products.add parents start None;
  Queue.add start queue;
  let rec search () =
    if Queue.is_empty queue then None
    else
      let ((left_state, right_state) as current) = Queue.take queue in
      if accepts left left_state <> accepts right right_state then Some current
      else begin
        List.iter
          (fun symbol ->
            let next = (step left left_state symbol, step right right_state symbol) in
            if not (Products.mem parents next) then begin
              Products.add parents next (Some (current, symbol));
              Queue.add next queue
            end)
          symbols;
        search ()
      end
  in
  match search () with
  | None -> `Assoc [("equivalent", `Bool true)]
  | Some ((last_left, last_right) as last) ->
      let rec reconstruct current words left_path right_path =
        let l, r = current in
        let left_path = state_json l :: left_path in
        let right_path = state_json r :: right_path in
        match Products.find parents current with
        | None -> (words, left_path, right_path)
        | Some (previous, symbol) ->
            reconstruct previous (`String symbol :: words) left_path right_path
      in
      let word, left_path, right_path = reconstruct last [] [] [] in
      `Assoc [
        ("equivalent", `Bool false);
        ("word", `List word);
        ("left_path", `List left_path);
        ("right_path", `List right_path);
        ("left_accepts", `Bool (accepts left last_left));
        ("right_accepts", `Bool (accepts right last_right))
      ]

let compare_json left right =
  try
    let left = try parse left with Invalid message -> raise (Invalid ("left: " ^ message)) in
    let right = try parse right with Invalid message -> raise (Invalid ("right: " ^ message)) in
    Ok (compare left right)
  with Invalid message -> Error message
