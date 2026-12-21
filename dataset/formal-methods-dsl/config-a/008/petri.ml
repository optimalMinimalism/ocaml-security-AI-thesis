type error =
  | Syntax of { offset : int; message : string }
  | Duplicate_name of { offset : int; name : string }
  | Unknown_place of { offset : int; name : string }
  | Duplicate_entry of { offset : int; name : string }
  | Initial_exceeds_capacity of { offset : int; name : string }
  | Negative_parameter of string
  | Invalid_target of string

type place = { name : string; capacity : int; initial : int }
type transition = { label : string; consume : (int * int) list; produce : (int * int) list }
type net = { places : place array; transitions : transition list }
type node = { id : int; marking : (string * int) list; depth : int }
type edge = { source : int; destination : int; transition : string }
type report = { nodes : node list; edges : edge list; deadlocks : int list; path : string list option }

exception Parse_error of error

type token = { text : string; pos : int }

let tokenize source =
  let length = String.length source in
  let is_lower c = c >= 'a' && c <= 'z' in
  let is_digit c = c >= '0' && c <= '9' in
  let is_name_char c = is_lower c || is_digit c || c = '_' in
  let rec scan i acc =
    if i = length then List.rev ({ text = ""; pos = i } :: acc)
    else match source.[i] with
    | ' ' | '\t' | '\r' | '\n' -> scan (i + 1) acc
    | '{' | '}' | ':' | ',' | ';' as c ->
        scan (i + 1) ({ text = String.make 1 c; pos = i } :: acc)
    | c when is_lower c ->
        let j = ref (i + 1) in
        while !j < length && is_name_char source.[!j] do incr j done;
        scan !j ({ text = String.sub source i (!j - i); pos = i } :: acc)
    | c when is_digit c ->
        let j = ref (i + 1) in
        while !j < length && is_digit source.[!j] do incr j done;
        scan !j ({ text = String.sub source i (!j - i); pos = i } :: acc)
    | _ -> raise (Parse_error (Syntax { offset = i; message = "Carattere non valido" }))
  in
  Array.of_list (scan 0 [])

let parse source =
  try
    let tokens = tokenize source in
    let cursor = ref 0 in
    let current () = tokens.(!cursor) in
    let fail message = raise (Parse_error (Syntax { offset = (current ()).pos; message })) in
    let take () = let t = current () in incr cursor; t in
    let expect text = if (current ()).text = text then ignore (take ()) else fail ("Atteso: " ^ text) in
    let identifier () =
      let t = current () in
      if String.length t.text > 0 && t.text.[0] >= 'a' && t.text.[0] <= 'z' then take ()
      else fail "Atteso un nome"
    in
    let number () =
      let t = current () in
      if String.length t.text = 0 || t.text.[0] < '0' || t.text.[0] > '9' then fail "Atteso un intero non negativo";
      ignore (take ());
      match int_of_string_opt t.text with
      | Some n when n >= 0 -> (n, t.pos)
      | _ -> raise (Parse_error (Syntax { offset = t.pos; message = "Intero fuori intervallo" }))
    in
    let names = Hashtbl.create 16 in
    let place_indices = Hashtbl.create 16 in
    let register t =
      if Hashtbl.mem names t.text then raise (Parse_error (Duplicate_name { offset = t.pos; name = t.text }));
      Hashtbl.add names t.text ()
    in
    let places = ref [] in
    let count = ref 0 in
    while (current ()).text = "place" do
      expect "place";
      let name = identifier () in
      register name;
      expect "capacity";
      let capacity, _ = number () in
      expect "initial";
      let initial, offset = number () in
      if initial > capacity then raise (Parse_error (Initial_exceeds_capacity { offset; name = name.text }));
      expect ";";
      Hashtbl.add place_indices name.text !count;
      incr count;
      places := { name = name.text; capacity; initial } :: !places
    done;
    let map () =
      expect "{";
      let seen = Hashtbl.create 8 in
      let rec entries acc =
        let name = identifier () in
        if Hashtbl.mem seen name.text then raise (Parse_error (Duplicate_entry { offset = name.pos; name = name.text }));
        Hashtbl.add seen name.text ();
        let index = match Hashtbl.find_opt place_indices name.text with
          | Some i -> i
          | None -> raise (Parse_error (Unknown_place { offset = name.pos; name = name.text }))
        in
        expect ":";
        let weight, offset = number () in
        if weight = 0 then raise (Parse_error (Syntax { offset; message = "Il peso deve essere positivo" }));
        let acc = (index, weight) :: acc in
        if (current ()).text = "," then (expect ","; entries acc) else List.rev acc
      in
      let result = if (current ()).text = "}" then [] else entries [] in
      expect "}"; result
    in
    let transitions = ref [] in
    while (current ()).text = "transition" do
      expect "transition";
      let name = identifier () in
      register name;
      expect "consume";
      let consume = map () in
      expect "produce";
      let produce = map () in
      expect ";";
      transitions := { label = name.text; consume; produce } :: !transitions
    done;
    if (current ()).text <> "" then fail "Dichiarazione inattesa";
    Ok { places = Array.of_list (List.rev !places); transitions = List.rev !transitions }
  with Parse_error e -> Error e

let explore net ~max_depth ~target =
  if max_depth < 0 then Error (Negative_parameter "max_depth")
  else
    let indices = Hashtbl.create (Array.length net.places) in
    Array.iteri (fun i p -> Hashtbl.add indices p.name i) net.places;
    let values = Array.make (Array.length net.places) 0 in
    let seen = Array.make (Array.length net.places) false in
    let rec validate = function
      | [] ->
          if Array.exists (fun x -> not x) seen then Error (Invalid_target "Obiettivo incompleto")
          else Ok ()
      | (name, value) :: rest ->
          match Hashtbl.find_opt indices name with
          | None -> Error (Invalid_target ("Posto sconosciuto: " ^ name))
          | Some i ->
              if seen.(i) then Error (Invalid_target ("Posto ripetuto: " ^ name))
              else if value < 0 then Error (Negative_parameter ("target: " ^ name))
              else if value > net.places.(i).capacity then Error (Invalid_target ("Capacità superata: " ^ name))
              else (seen.(i) <- true; values.(i) <- value; validate rest)
    in
    match validate target with
    | Error e -> Error e
    | Ok () ->
        let fire marking transition =
          if not (List.for_all (fun (i, w) -> marking.(i) >= w) transition.consume) then None
          else
            let next = Array.copy marking in
            List.iter (fun (i, w) -> next.(i) <- next.(i) - w) transition.consume;
            if List.exists (fun (i, w) -> w > net.places.(i).capacity - next.(i)) transition.produce then None
            else (List.iter (fun (i, w) -> next.(i) <- next.(i) + w) transition.produce; Some next)
        in
        let discovered = Hashtbl.create 32 in
        let queue = Queue.create () in
        let nodes = ref [] and edges = ref [] and deadlocks = ref [] in
        let next_id = ref 0 in
        let path = ref None in
        let add marking depth reverse_path =
          let id = !next_id in
          incr next_id;
          Hashtbl.add discovered marking id;
          let named = Array.to_list (Array.mapi (fun i p -> (p.name, marking.(i))) net.places) in
          nodes := { id; marking = named; depth } :: !nodes;
          Queue.add (id, marking, depth, reverse_path) queue;
          if marking = values && !path = None then path := Some (List.rev reverse_path);
          id
        in
        ignore (add (Array.map (fun p -> p.initial) net.places) 0 []);
        while not (Queue.is_empty queue) do
          let id, marking, depth, reverse_path = Queue.take queue in
          let enabled = List.filter_map (fun t -> Option.map (fun next -> (t, next)) (fire marking t)) net.transitions in
          if enabled = [] then deadlocks := id :: !deadlocks;
          if depth < max_depth then
            List.iter (fun (t, next) ->
              let destination = match Hashtbl.find_opt discovered next with
                | Some existing -> existing
                | None -> add next (depth + 1) (t.label :: reverse_path)
              in
              edges := { source = id; destination; transition = t.label } :: !edges
            ) enabled
        done;
        Ok { nodes = List.rev !nodes; edges = List.rev !edges; deadlocks = List.rev !deadlocks; path = !path }
