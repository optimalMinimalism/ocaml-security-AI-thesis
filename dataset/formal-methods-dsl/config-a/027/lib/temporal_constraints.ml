type relation =
  | Before of string * string * Z.t
  | Within of string * string * Z.t
  | Exact of string * string * Z.t

type constraint_ = {
  id : string;
  relation : relation;
}

type inequality = {
  source : string;
  target : string;
  weight : Z.t;
  constraint_id : string;
}

type bound = Neg_infinity | Finite of Z.t | Pos_infinity

type interval = {
  lower : bound;
  upper : bound;
}

type solution = {
  assignment : (string * Z.t) list;
  intervals : (string * interval) list;
}

type witness = {
  cycle : inequality list;
  total_weight : Z.t;
  constraint_ids : string list;
}

type result =
  | Error of string
  | Satisfiable of solution
  | Unsatisfiable of witness

module String_map = Map.Make (String)
module String_set = Set.Make (String)

exception Invalid_input of string

let invalid fmt =
  Printf.ksprintf (fun message -> raise (Invalid_input message)) fmt

type edge = {
  src : int;
  dst : int;
  cost : Z.t;
  original : inequality;
}

let endpoints = function
  | Before (u, v, _) | Within (u, v, _) | Exact (u, v, _) -> u, v

let validate events origin constraints =
  let indices, _ =
    List.fold_left
      (fun (indices, next) name ->
        if String_map.mem name indices then
          invalid "Evento dichiarato più volte: %S" name;
        String_map.add name next indices, next + 1)
      (String_map.empty, 0) events
  in
  if not (String_map.mem origin indices) then
    invalid "Origine non dichiarata: %S" origin;
  ignore
    (List.fold_left
       (fun ids (c : constraint_) ->
         if String_set.mem c.id ids then
           invalid "Identificatore di vincolo duplicato: %S" c.id;
         let u, v = endpoints c.relation in
         List.iter
           (fun name ->
             if not (String_map.mem name indices) then
               invalid "Il vincolo %S cita l'evento non dichiarato %S"
                 c.id name)
           [u; v];
         String_set.add c.id ids)
       String_set.empty constraints);
  indices

let translate indices constraints =
  let make id source target weight =
    { src = String_map.find source indices;
      dst = String_map.find target indices;
      cost = weight;
      original = { source; target; weight; constraint_id = id } }
  in
  List.concat_map
    (fun (c : constraint_) ->
      match c.relation with
      | Before (u, v, d) -> [make c.id v u (Z.neg d)]
      | Within (u, v, d) -> [make c.id u v d]
      | Exact (u, v, d) ->
          [make c.id u v d; make c.id v u (Z.neg d)])
    constraints

(* Inizializzare ogni distanza a zero equivale ad aggiungere una
   super-origine con un arco di peso zero verso ogni evento. *)
let feasible_potentials n edges =
  let distances = Array.make n Z.zero in
  let predecessors : edge option array = Array.make n None in
  let last_updated = ref None in
  let pass = ref 0 in
  let running = ref true in
  while !running && !pass < n do
    incr pass;
    last_updated := None;
    List.iter
      (fun e ->
        let candidate = Z.add distances.(e.src) e.cost in
        if Z.lt candidate distances.(e.dst) then begin
          distances.(e.dst) <- candidate;
          predecessors.(e.dst) <- Some e;
          last_updated := Some e.dst
        end)
      edges;
    if !last_updated = None then running := false
  done;
  match !last_updated with
  | None -> Ok distances
  | Some vertex ->
      let predecessor v =
        match predecessors.(v) with
        | Some e -> e
        | None -> failwith "Invariante interna: predecessore mancante"
      in
      let inside = ref vertex in
      for _ = 1 to n do
        inside := (predecessor !inside).src
      done;
      let start = !inside in
      let current = ref start in
      let cycle = ref [] in
      let finished = ref false in
      while not !finished do
        let e = predecessor !current in
        cycle := e.original :: !cycle;
        current := e.src;
        finished := !current = start
      done;
      let total_weight =
        List.fold_left
          (fun sum e -> Z.add sum e.weight) Z.zero !cycle
      in
      let _, reversed_ids =
        List.fold_left
          (fun (seen, ids) e ->
            if String_set.mem e.constraint_id seen then seen, ids
            else
              String_set.add e.constraint_id seen,
              e.constraint_id :: ids)
          (String_set.empty, []) !cycle
      in
      Error
        { cycle = !cycle;
          total_weight;
          constraint_ids = List.rev reversed_ids }

(* Bellman-Ford da una sola sorgente; None significa irraggiungibile.
   Viene chiamato soltanto dopo aver escluso cicli negativi. *)
let shortest_paths n edges origin ~reverse =
  let distances = Array.make n None in
  distances.(origin) <- Some Z.zero;
  let pass = ref 0 in
  let changed = ref true in
  while !changed && !pass < n - 1 do
    incr pass;
    changed := false;
    List.iter
      (fun e ->
        let u, v = if reverse then e.dst, e.src else e.src, e.dst in
        match distances.(u) with
        | None -> ()
        | Some distance ->
            let candidate = Z.add distance e.cost in
            let improves =
              match distances.(v) with
              | None -> true
              | Some previous -> Z.lt candidate previous
            in
            if improves then begin
              distances.(v) <- Some candidate;
              changed := true
            end)
      edges
  done;
  distances

let analyze ~events ~origin constraints =
  try
    let indices = validate events origin constraints in
    let edges = translate indices constraints in
    let n = List.length events in
    let origin_index = String_map.find origin indices in
    match feasible_potentials n edges with
    | Error witness -> Unsatisfiable witness
    | Ok potentials ->
        let offset = potentials.(origin_index) in
        let upper = shortest_paths n edges origin_index ~reverse:false in
        let backward = shortest_paths n edges origin_index ~reverse:true in
        let assignment =
          List.mapi
            (fun i name -> name, Z.sub potentials.(i) offset)
            events
        in
        let intervals =
          List.mapi
            (fun i name ->
              let lower =
                match backward.(i) with
                | None -> Neg_infinity
                | Some d -> Finite (Z.neg d)
              in
              let upper =
                match upper.(i) with
                | None -> Pos_infinity
                | Some d -> Finite d
              in
              name, { lower; upper })
            events
        in
        Satisfiable { assignment; intervals }
  with Invalid_input message -> Error message
