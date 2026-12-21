type error_kind =
  | Syntax
  | Duplicate_name
  | Unknown_place
  | Repeated_entry
  | Initial_over_capacity
  | Negative_parameter
  | Invalid_weight
  | Invalid_target

type error = { kind : error_kind; message : string; offset : int option }
exception Failure_detail of error

let fail ?offset kind message =
  raise (Failure_detail { kind; message; offset })

let string_of_error e =
  match e.offset with
  | None -> e.message
  | Some n -> Printf.sprintf "offset %d: %s" n e.message

type place = { pname : string; capacity : int; initial : int }
type transition = {
  tname : string;
  consume : (int * int) list;
  produce : (int * int) list;
}
type net = { places : place array; transitions : transition array }
type marking = (string * int) list
type node = { id : int; marking : marking; depth : int }
type edge = { source : int; transition : string; destination : int }
type report = {
  nodes : node list;
  edges : edge list;
  deadlocks : int list;
  shortest_path : string list option;
}

type token_kind = Word of string | Number of string | Symbol of char | Eof
type token = { token : token_kind; at : int }
type parser = { tokens : token array; mutable cursor : int }

let is_lower c = c >= 'a' && c <= 'z'
let is_digit c = c >= '0' && c <= '9'
let is_tail c = is_lower c || is_digit c || c = '_'

let lex text =
  let length = String.length text in
  let rec scan i acc =
    if i = length then
      Array.of_list (List.rev ({ token = Eof; at = i } :: acc))
    else
      match text.[i] with
      | ' ' | '\t' | '\r' | '\n' -> scan (i + 1) acc
      | ('{' | '}' | ':' | ',' | ';') as c ->
          scan (i + 1) ({ token = Symbol c; at = i } :: acc)
      | c when is_lower c ->
          let j = ref (i + 1) in
          while !j < length && is_tail text.[!j] do incr j done;
          let word = String.sub text i (!j - i) in
          scan !j ({ token = Word word; at = i } :: acc)
      | c when is_digit c || c = '-' ->
          let j = ref (if c = '-' then i + 1 else i) in
          let start = !j in
          while !j < length && is_digit text.[!j] do incr j done;
          if !j = start then fail ~offset:i Syntax "expected digits";
          let number = String.sub text i (!j - i) in
          scan !j ({ token = Number number; at = i } :: acc)
      | c -> fail ~offset:i Syntax (Printf.sprintf "unexpected character %C" c)
  in
  scan 0 []

let peek p = p.tokens.(p.cursor)
let take p = let t = peek p in p.cursor <- p.cursor + 1; t
let syntax p message = fail ~offset:(peek p).at Syntax message

let expect_word p expected =
  match (peek p).token with
  | Word actual when actual = expected -> ignore (take p)
  | _ -> syntax p ("expected " ^ expected)

let expect_symbol p expected =
  match (peek p).token with
  | Symbol actual when actual = expected -> ignore (take p)
  | _ -> syntax p (Printf.sprintf "expected %C" expected)

let name p =
  match peek p with
  | { token = Word value; at } -> ignore (take p); (value, at)
  | _ -> syntax p "expected a name"

let quantity p ~positive =
  match peek p with
  | { token = Number text; at } ->
      ignore (take p);
      let value =
        match int_of_string_opt text with
        | Some n -> n
        | None -> fail ~offset:at Syntax "integer outside OCaml int range"
      in
      if value < 0 then
        fail ~offset:at Negative_parameter "quantity must not be negative";
      if positive && value = 0 then
        fail ~offset:at Invalid_weight "arc weight must be strictly positive";
      (value, at)
  | _ -> syntax p "expected an integer"

let parse text =
  try
    let p = { tokens = lex text; cursor = 0 } in
    let declared = Hashtbl.create 16 in
    let place_indices = Hashtbl.create 16 in
    let places_rev = ref [] in
    let transitions_rev = ref [] in
    let next_place = ref 0 in
    let register n at =
      if Hashtbl.mem declared n then
        fail ~offset:at Duplicate_name ("duplicate declaration: " ^ n);
      Hashtbl.add declared n ()
    in
    let rec read_places () =
      match (peek p).token with
      | Word "place" ->
          ignore (take p);
          let n, at = name p in
          register n at;
          expect_word p "capacity";
          let capacity, _ = quantity p ~positive:false in
          expect_word p "initial";
          let initial, initial_at = quantity p ~positive:false in
          if initial > capacity then
            fail ~offset:initial_at Initial_over_capacity
              ("initial quantity exceeds capacity: " ^ n);
          expect_symbol p ';';
          Hashtbl.add place_indices n !next_place;
          incr next_place;
          places_rev := { pname = n; capacity; initial } :: !places_rev;
          read_places ()
      | _ -> ()
    in
    read_places ();
    let read_map () =
      expect_symbol p '{';
      let seen = Hashtbl.create 8 in
      let entry () =
        let n, at = name p in
        if Hashtbl.mem seen n then
          fail ~offset:at Repeated_entry ("repeated map entry: " ^ n);
        Hashtbl.add seen n ();
        let index =
          match Hashtbl.find_opt place_indices n with
          | Some i -> i
          | None -> fail ~offset:at Unknown_place ("unknown place: " ^ n)
        in
        expect_symbol p ':';
        let weight, _ = quantity p ~positive:true in
        (index, weight)
      in
      match (peek p).token with
      | Symbol '}' -> ignore (take p); []
      | _ ->
          let rec rest acc =
            match (peek p).token with
            | Symbol ',' ->
                ignore (take p);
                let item = entry () in
                rest (item :: acc)
            | Symbol '}' -> ignore (take p); List.rev acc
            | _ -> syntax p "expected ',' or '}'"
          in
          let first = entry () in
          rest [first]
    in
    let rec read_transitions () =
      match (peek p).token with
      | Word "transition" ->
          ignore (take p);
          let n, at = name p in
          register n at;
          expect_word p "consume";
          let consume = read_map () in
          expect_word p "produce";
          let produce = read_map () in
          expect_symbol p ';';
          transitions_rev := { tname = n; consume; produce } :: !transitions_rev;
          read_transitions ()
      | Eof -> ()
      | _ -> syntax p "expected a transition declaration or end of source"
    in
    read_transitions ();
    Ok {
      places = Array.of_list (List.rev !places_rev);
      transitions = Array.of_list (List.rev !transitions_rev);
    }
  with Failure_detail e -> Error e

(* Consume from the old marking first. Test production with subtraction,
   avoiding overflow even when a capacity is max_int. The temporary marking
   is private, so firing is simultaneous from the caller's perspective. *)
let fire net marking transition =
  if not (List.for_all (fun (i, w) -> marking.(i) >= w) transition.consume)
  then None
  else begin
    let next = Array.copy marking in
    List.iter (fun (i, w) -> next.(i) <- next.(i) - w) transition.consume;
    if not (List.for_all
      (fun (i, w) -> w <= net.places.(i).capacity - next.(i))
      transition.produce)
    then None
    else begin
      List.iter (fun (i, w) -> next.(i) <- next.(i) + w) transition.produce;
      Some next
    end
  end

let explore net ~max_depth ~target =
  try
    if max_depth < 0 then
      fail Negative_parameter "max_depth must not be negative";
    let indices = Hashtbl.create (Array.length net.places) in
    Array.iteri (fun i p -> Hashtbl.add indices p.pname i) net.places;
    let goal = Array.make (Array.length net.places) 0 in
    let seen_target = Array.make (Array.length net.places) false in
    List.iter (fun (n, value) ->
      let i = match Hashtbl.find_opt indices n with
        | Some i -> i
        | None -> fail Unknown_place ("unknown target place: " ^ n)
      in
      if seen_target.(i) then
        fail Repeated_entry ("repeated target entry: " ^ n);
      seen_target.(i) <- true;
      if value < 0 then
        fail Negative_parameter ("negative target quantity: " ^ n);
      if value > net.places.(i).capacity then
        fail Invalid_target ("target exceeds capacity: " ^ n);
      goal.(i) <- value
    ) target;
    Array.iteri (fun i present ->
      if not present then
        fail Invalid_target ("missing target place: " ^ net.places.(i).pname)
    ) seen_target;
    let initial = Array.map (fun p -> p.initial) net.places in
    let as_marking values =
      Array.to_list (Array.mapi (fun i p -> p.pname, values.(i)) net.places)
    in
    (* Keys are immutable arrays after insertion. Structural hashing/equality
       identifies markings independently of the path used to discover them. *)
    let visited = Hashtbl.create 128 in
    let parents = Hashtbl.create 128 in
    let queue = Queue.create () in
    let nodes_rev = ref [] in
    let edges_rev = ref [] in
    let deadlocks_rev = ref [] in
    let next_id = ref 0 in
    let goal_id = ref None in
    let discover marking depth parent =
      let id = !next_id in
      incr next_id;
      Hashtbl.add visited marking id;
      Hashtbl.add parents id parent;
      nodes_rev := { id; marking = as_marking marking; depth } :: !nodes_rev;
      Queue.add (id, marking, depth) queue;
      if marking = goal && !goal_id = None then goal_id := Some id;
      id
    in
    ignore (discover initial 0 None);
    while not (Queue.is_empty queue) do
      let source, marking, depth = Queue.take queue in
      let has_move = ref false in
      Array.iter (fun t ->
        match fire net marking t with
        | None -> ()
        | Some next ->
            has_move := true;
            if depth < max_depth then begin
              let destination =
                match Hashtbl.find_opt visited next with
                | Some id -> id
                | None -> discover next (depth + 1) (Some (source, t.tname))
              in
              edges_rev := { source; transition = t.tname; destination } :: !edges_rev
            end
      ) net.transitions;
      if not !has_move then deadlocks_rev := source :: !deadlocks_rev
    done;
    let shortest_path =
      match !goal_id with
      | None -> None
      | Some id ->
          let rec trace current acc =
            match Hashtbl.find parents current with
            | None -> acc
            | Some (previous, label) -> trace previous (label :: acc)
          in
          Some (trace id [])
    in
    Ok {
      nodes = List.rev !nodes_rev;
      edges = List.rev !edges_rev;
      deadlocks = List.rev !deadlocks_rev;
      shortest_path;
    }
  with Failure_detail e -> Error e
