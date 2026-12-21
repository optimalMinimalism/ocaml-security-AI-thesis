type error_kind =
  | Syntax_error
  | Duplicate_name of string
  | Unknown_place of string
  | Repeated_map_entry of string
  | Negative_parameter of string
  | Nonpositive_weight of string
  | Initial_over_capacity of string
  | Duplicate_target of string
  | Incomplete_target of string list
  | Target_over_capacity of string

type error = { kind : error_kind; offset : int option; message : string }
type place = { name : string; capacity : int; initial : int }
type transition = {
  name : string;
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

exception Invalid of error

let fail ?offset kind message = raise (Invalid { kind; offset; message })
let string_of_error e =
  match e.offset with
  | None -> e.message
  | Some n -> Printf.sprintf "Offset %d: %s" n e.message

type token_kind = Word of string | Number of int | Symbol of char | Eof
type token = { token : token_kind; pos : int }
type parser = { text : string; mutable cursor : int; mutable look : token }

let lower c = c >= 'a' && c <= 'z'
let digit c = c >= '0' && c <= '9'
let name_char c = lower c || digit c || c = '_'

let lex p =
  let s = p.text in
  let n = String.length s in
  while p.cursor < n &&
    (match s.[p.cursor] with ' ' | '\t' | '\r' | '\n' -> true | _ -> false)
  do p.cursor <- p.cursor + 1 done;
  let start = p.cursor in
  if start = n then { token = Eof; pos = start }
  else
    let c = s.[start] in
    if lower c then begin
      p.cursor <- start + 1;
      while p.cursor < n && name_char s.[p.cursor] do
        p.cursor <- p.cursor + 1
      done;
      { token = Word (String.sub s start (p.cursor - start)); pos = start }
    end else if digit c || (c = '-' && start + 1 < n && digit s.[start + 1]) then begin
      p.cursor <- start + 1;
      while p.cursor < n && digit s.[p.cursor] do p.cursor <- p.cursor + 1 done;
      let raw = String.sub s start (p.cursor - start) in
      match int_of_string_opt raw with
      | Some value -> { token = Number value; pos = start }
      | None -> fail ~offset:start Syntax_error "Intero fuori dall'intervallo OCaml int"
    end else if List.mem c ['{'; '}'; ':'; ','; ';'] then begin
      p.cursor <- start + 1;
      { token = Symbol c; pos = start }
    end else fail ~offset:start Syntax_error "Carattere non valido"

let advance p = p.look <- lex p
let syntax p message = fail ~offset:p.look.pos Syntax_error message
let word p expected =
  match p.look.token with
  | Word s when s = expected -> advance p
  | _ -> syntax p ("Atteso " ^ expected)
let symbol p expected =
  match p.look.token with
  | Symbol c when c = expected -> advance p
  | _ -> syntax p (Printf.sprintf "Atteso '%c'" expected)
let identifier p =
  match p.look.token with
  | Word s -> let pos = p.look.pos in advance p; (s, pos)
  | _ -> syntax p "Atteso un nome [a-z][a-z0-9_]*"
let quantity p label =
  match p.look.token with
  | Number n ->
      let pos = p.look.pos in
      if n < 0 then fail ~offset:pos (Negative_parameter label)
        ("Parametro negativo: " ^ label);
      advance p;
      (n, pos)
  | _ -> syntax p "Attesa una quantità intera"

let parse text =
  try
    let p = { text; cursor = 0; look = { token = Eof; pos = 0 } } in
    advance p;
    let names = Hashtbl.create 16 in
    let indices = Hashtbl.create 16 in
    let places_rev = ref [] in
    let count = ref 0 in
    let declare name pos =
      if Hashtbl.mem names name then
        fail ~offset:pos (Duplicate_name name) ("Nome duplicato: " ^ name);
      Hashtbl.add names name ()
    in
    while p.look.token = Word "place" do
      advance p;
      let name, pos = identifier p in
      declare name pos;
      word p "capacity";
      let capacity, _ = quantity p ("capacity di " ^ name) in
      word p "initial";
      let initial, initial_pos = quantity p ("initial di " ^ name) in
      if initial > capacity then
        fail ~offset:initial_pos (Initial_over_capacity name)
          ("Marcatura iniziale oltre capacità: " ^ name);
      symbol p ';';
      Hashtbl.add indices name !count;
      incr count;
      places_rev := { name; capacity; initial } :: !places_rev
    done;
    let read_map () =
      symbol p '{';
      let seen = Hashtbl.create 8 in
      let entry () =
        let name, pos = identifier p in
        if Hashtbl.mem seen name then
          fail ~offset:pos (Repeated_map_entry name) ("Voce ripetuta nella mappa: " ^ name);
        Hashtbl.add seen name ();
        let index = match Hashtbl.find_opt indices name with
          | Some i -> i
          | None -> fail ~offset:pos (Unknown_place name) ("Posto inesistente: " ^ name)
        in
        symbol p ':';
        let weight, weight_pos = quantity p ("peso di " ^ name) in
        if weight = 0 then fail ~offset:weight_pos (Nonpositive_weight name)
          ("Il peso deve essere strettamente positivo: " ^ name);
        (index, weight)
      in
      let entries =
        if p.look.token = Symbol '}' then []
        else begin
          let result = ref [entry ()] in
          while p.look.token = Symbol ',' do
            advance p;
            result := entry () :: !result
          done;
          List.rev !result
        end
      in
      symbol p '}';
      entries
    in
    let transitions_rev = ref [] in
    while p.look.token = Word "transition" do
      advance p;
      let name, pos = identifier p in
      declare name pos;
      word p "consume";
      let consume = read_map () in
      word p "produce";
      let produce = read_map () in
      symbol p ';';
      transitions_rev := { name; consume; produce } :: !transitions_rev
    done;
    if p.look.token <> Eof then
      syntax p "Attesa una transizione o la fine del sorgente (i posti devono precedere le transizioni)";
    Ok {
      places = Array.of_list (List.rev !places_rev);
      transitions = Array.of_list (List.rev !transitions_rev);
    }
  with Invalid error -> Error error

(* Il consumo si verifica sulla marcatura precedente. La produzione si
   verifica dopo tutti i consumi: questo evita anche overflow intermedi. *)
let fire net marking transition =
  if not (List.for_all (fun (i, w) -> marking.(i) >= w) transition.consume)
  then None
  else begin
    let next = Array.copy marking in
    List.iter (fun (i, w) -> next.(i) <- next.(i) - w) transition.consume;
    let fits = List.for_all
      (fun (i, w) -> w <= net.places.(i).capacity - next.(i))
      transition.produce
    in
    if not fits then None
    else begin
      List.iter (fun (i, w) -> next.(i) <- next.(i) + w) transition.produce;
      Some next
    end
  end

type state = {
  sid : int;
  values : int array;
  distance : int;
  parent : (state * string) option;
}

let explore net ~max_depth ~target =
  try
    if max_depth < 0 then fail (Negative_parameter "max_depth")
      "max_depth deve essere non negativo";
    let indices = Hashtbl.create (Array.length net.places) in
    Array.iteri (fun i (p : place) -> Hashtbl.add indices p.name i) net.places;
    let target_values = Array.make (Array.length net.places) 0 in
    let seen_target = Hashtbl.create (Array.length net.places) in
    List.iter (fun (name, value) ->
      if Hashtbl.mem seen_target name then
        fail (Duplicate_target name) ("Posto ripetuto nell'obiettivo: " ^ name);
      Hashtbl.add seen_target name ();
      let i = match Hashtbl.find_opt indices name with
        | Some i -> i
        | None -> fail (Unknown_place name) ("Posto inesistente nell'obiettivo: " ^ name)
      in
      if value < 0 then fail (Negative_parameter ("target " ^ name))
        ("Quantità negativa nell'obiettivo: " ^ name);
      if value > net.places.(i).capacity then
        fail (Target_over_capacity name) ("Obiettivo oltre capacità: " ^ name);
      target_values.(i) <- value
    ) target;
    let missing = Array.to_list net.places
      |> List.filter_map (fun (p : place) ->
        if Hashtbl.mem seen_target p.name then None else Some p.name)
    in
    if missing <> [] then fail (Incomplete_target missing)
      ("Obiettivo incompleto, posti mancanti: " ^ String.concat ", " missing);
    let discovered = Hashtbl.create 128 in
    let queue = Queue.create () in
    let states_rev = ref [] in
    let next_id = ref 0 in
    let discover values distance parent =
      let state = { sid = !next_id; values; distance; parent } in
      incr next_id;
      (* Le chiavi sono array che non vengono più modificati. *)
      Hashtbl.add discovered values state;
      states_rev := state :: !states_rev;
      Queue.add state queue;
      state
    in
    ignore (discover (Array.map (fun (p : place) -> p.initial) net.places) 0 None);
    let edges_rev = ref [] in
    let deadlocks_rev = ref [] in
    while not (Queue.is_empty queue) do
      let state = Queue.take queue in
      let has_move = ref false in
      Array.iter (fun transition ->
        match fire net state.values transition with
        | None -> ()
        | Some values ->
            has_move := true;
            if state.distance < max_depth then begin
              let destination = match Hashtbl.find_opt discovered values with
                | Some existing -> existing
                | None -> discover values (state.distance + 1)
                    (Some (state, transition.name))
              in
              edges_rev := {
                source = state.sid;
                transition = transition.name;
                destination = destination.sid;
              } :: !edges_rev
            end
      ) net.transitions;
      if not !has_move then deadlocks_rev := state.sid :: !deadlocks_rev
    done;
    let shortest_path = match Hashtbl.find_opt discovered target_values with
      | None -> None
      | Some state ->
          let rec backtrack current path =
            match current.parent with
            | None -> path
            | Some (previous, label) -> backtrack previous (label :: path)
          in
          Some (backtrack state [])
    in
    let nodes = List.rev_map (fun state -> {
      id = state.sid;
      depth = state.distance;
      marking = Array.to_list (Array.mapi
        (fun i value -> (net.places.(i).name, value)) state.values);
    }) !states_rev in
    Ok {
      nodes;
      edges = List.rev !edges_rev;
      deadlocks = List.rev !deadlocks_rev;
      shortest_path;
    }
  with Invalid error -> Error error
