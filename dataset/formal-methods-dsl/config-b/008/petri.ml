type error =
  | Syntax_error of { offset : int; message : string }
  | Duplicate_name of { offset : int; name : string }
  | Unknown_place of { offset : int; name : string }
  | Duplicate_map_entry of { offset : int; name : string }
  | Initial_over_capacity of { offset : int; name : string }
  | Negative_parameter of { parameter : string; value : int }
  | Invalid_target of string

type place = { name : string; capacity : int; initial : int }
type transition = { name : string; consume : int array; produce : int array }
type net = { places : place array; transitions : transition array }
type marking = (string * int) list
type node = { id : int; marking : marking; depth : int }
type edge = { source : int; transition : string; destination : int }
type report = { nodes : node list; edges : edge list; deadlocks : int list; path : string list option }

exception Error of error

type token_kind = Word of string | Number of int | Symbol of char | End
type token = { kind : token_kind; offset : int }

let tokenize source =
  let length = String.length source in
  let is_lower c = c >= 'a' && c <= 'z' in
  let is_digit c = c >= '0' && c <= '9' in
  let is_name_char c = is_lower c || is_digit c || c = '_' in
  let rec scan i acc =
    if i = length then List.rev ({ kind = End; offset = i } :: acc)
    else match source.[i] with
    | ' ' | '\t' | '\r' | '\n' -> scan (i + 1) acc
    | ('{' | '}' | ':' | ',' | ';') as c ->
        scan (i + 1) ({ kind = Symbol c; offset = i } :: acc)
    | c when is_lower c ->
        let j = ref (i + 1) in
        while !j < length && is_name_char source.[!j] do incr j done;
        let word = String.sub source i (!j - i) in
        scan !j ({ kind = Word word; offset = i } :: acc)
    | c when is_digit c ->
        let j = ref (i + 1) in
        while !j < length && is_digit source.[!j] do incr j done;
        let text = String.sub source i (!j - i) in
        let n = match int_of_string_opt text with
          | Some n when n >= 0 -> n
          | _ -> raise (Error (Syntax_error { offset = i; message = "integer out of range" }))
        in
        scan !j ({ kind = Number n; offset = i } :: acc)
    | _ -> raise (Error (Syntax_error { offset = i; message = "unexpected character" }))
  in
  Array.of_list (scan 0 [])

let parse source =
  try
    let tokens = tokenize source in
    let pos = ref 0 in
    let current () = tokens.(!pos) in
    let advance () = let t = current () in incr pos; t in
    let syntax message = raise (Error (Syntax_error { offset = (current ()).offset; message })) in
    let keyword expected = match (current ()).kind with
      | Word w when w = expected -> ignore (advance ())
      | _ -> syntax ("expected " ^ expected)
    in
    let symbol expected = match (current ()).kind with
      | Symbol c when c = expected -> ignore (advance ())
      | _ -> syntax (Printf.sprintf "expected '%c'" expected)
    in
    let identifier () = match (current ()).kind with
      | Word w -> let t = advance () in (w, t.offset)
      | _ -> syntax "expected identifier"
    in
    let number () = match (current ()).kind with
      | Number n -> let t = advance () in (n, t.offset)
      | _ -> syntax "expected non-negative integer"
    in
    let names = Hashtbl.create 16 in
    let place_indices = Hashtbl.create 16 in
    let places_rev = ref [] in
    let place_count = ref 0 in
    let declare name offset =
      if Hashtbl.mem names name then raise (Error (Duplicate_name { offset; name }));
      Hashtbl.add names name ()
    in
    let rec parse_places () = match (current ()).kind with
      | Word "place" ->
          ignore (advance ());
          let name, offset = identifier () in
          declare name offset;
          keyword "capacity"; let capacity, _ = number () in
          keyword "initial"; let initial, initial_offset = number () in
          if initial > capacity then raise (Error (Initial_over_capacity { offset = initial_offset; name }));
          symbol ';';
          Hashtbl.add place_indices name !place_count;
          incr place_count;
          places_rev := { name; capacity; initial } :: !places_rev;
          parse_places ()
      | _ -> ()
    in
    parse_places ();
    let places = Array.of_list (List.rev !places_rev) in
    let parse_map () =
      let values = Array.make (Array.length places) 0 in
      let seen = Hashtbl.create 8 in
      symbol '{';
      let rec entries () =
        let name, offset = identifier () in
        if Hashtbl.mem seen name then raise (Error (Duplicate_map_entry { offset; name }));
        Hashtbl.add seen name ();
        let index = match Hashtbl.find_opt place_indices name with
          | Some i -> i
          | None -> raise (Error (Unknown_place { offset; name }))
        in
        symbol ':';
        let weight, weight_offset = number () in
        if weight = 0 then raise (Error (Syntax_error { offset = weight_offset; message = "weight must be positive" }));
        values.(index) <- weight;
        match (current ()).kind with
        | Symbol ',' -> ignore (advance ()); entries ()
        | _ -> ()
      in
      (match (current ()).kind with Symbol '}' -> () | _ -> entries ());
      symbol '}'; values
    in
    let transitions_rev = ref [] in
    let rec parse_transitions () = match (current ()).kind with
      | Word "transition" ->
          ignore (advance ());
          let name, offset = identifier () in
          declare name offset;
          keyword "consume"; let consume = parse_map () in
          keyword "produce"; let produce = parse_map () in
          symbol ';';
          transitions_rev := { name; consume; produce } :: !transitions_rev;
          parse_transitions ()
      | End -> ()
      | _ -> syntax "expected transition or end of input"
    in
    parse_transitions ();
    Ok { places; transitions = Array.of_list (List.rev !transitions_rev) }
  with Error e -> Result.Error e

let explore net ~max_depth ~target =
  try
    if max_depth < 0 then raise (Error (Negative_parameter { parameter = "max_depth"; value = max_depth }));
    let count = Array.length net.places in
    let indices = Hashtbl.create count in
    Array.iteri (fun i (p : place) -> Hashtbl.add indices p.name i) net.places;
    let goal = Array.make count 0 in
    let seen_target = Hashtbl.create count in
    List.iter (fun (name, value) ->
      if value < 0 then raise (Error (Negative_parameter { parameter = "target." ^ name; value }));
      let i = match Hashtbl.find_opt indices name with
        | None -> raise (Error (Invalid_target ("unknown place: " ^ name)))
        | Some i -> i
      in
      if Hashtbl.mem seen_target name then raise (Error (Invalid_target ("duplicate place: " ^ name)));
      Hashtbl.add seen_target name ();
      if value > net.places.(i).capacity then raise (Error (Invalid_target ("capacity exceeded: " ^ name)));
      goal.(i) <- value
    ) target;
    if Hashtbl.length seen_target <> count then raise (Error (Invalid_target "target must contain every place exactly once"));
    let marking values = Array.to_list (Array.mapi (fun i (p : place) -> (p.name, values.(i))) net.places) in
    let initial = Array.map (fun (p : place) -> p.initial) net.places in
    let visited = Hashtbl.create 32 in
    let queue = Queue.create () in
    let nodes_rev = ref [] and edges_rev = ref [] and deadlocks_rev = ref [] in
    let next_id = ref 0 in
    let paths = Hashtbl.create 32 in
    let goal_id = ref None in
    let add_node values depth parent =
      let id = !next_id in incr next_id;
      Hashtbl.add visited values id;
      Hashtbl.add paths id parent;
      Queue.add (id, values, depth) queue;
      nodes_rev := { id; marking = marking values; depth } :: !nodes_rev;
      if values = goal && !goal_id = None then goal_id := Some id;
      id
    in
    ignore (add_node initial 0 None);
    let fire values (t : transition) =
      let result = Array.make count 0 in
      let enabled = ref true in
      for i = 0 to count - 1 do
        if t.consume.(i) > values.(i) then enabled := false
        else begin
          let remaining = values.(i) - t.consume.(i) in
          if t.produce.(i) > net.places.(i).capacity - remaining then enabled := false
          else result.(i) <- remaining + t.produce.(i)
        end
      done;
      if !enabled then Some result else None
    in
    while not (Queue.is_empty queue) do
      let id, values, depth = Queue.take queue in
      let has_move = ref false in
      Array.iter (fun (t : transition) ->
        match fire values t with
        | None -> ()
        | Some successor ->
            has_move := true;
            if depth < max_depth then begin
              let destination = match Hashtbl.find_opt visited successor with
                | Some existing -> existing
                | None -> add_node successor (depth + 1) (Some (id, t.name))
              in
              edges_rev := { source = id; transition = t.name; destination } :: !edges_rev
            end
      ) net.transitions;
      if not !has_move then deadlocks_rev := id :: !deadlocks_rev
    done;
    let rec reconstruct id acc = match Hashtbl.find paths id with
      | None -> acc
      | Some (previous, transition) -> reconstruct previous (transition :: acc)
    in
    let path = Option.map (fun id -> reconstruct id []) !goal_id in
    Ok { nodes = List.rev !nodes_rev; edges = List.rev !edges_rev; deadlocks = List.rev !deadlocks_rev; path }
  with Error e -> Result.Error e
