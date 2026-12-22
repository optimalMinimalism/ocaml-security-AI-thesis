type relation =
  | Before of string * string * Z.t
  | Within of string * string * Z.t
  | Exact of string * string * Z.t

type constraint_ = { id : string; relation : relation }
type bound = Neg_infinity | Finite of Z.t | Pos_infinity
type interval = { lower : bound; upper : bound }
type edge = {
  source : string;
  target : string;
  weight : Z.t;
  constraint_id : string;
}
type solution = {
  assignment : (string * Z.t) list;
  intervals : (string * interval) list;
}
type witness = {
  cycle : edge list;
  constraint_ids : string list;
  total_weight : Z.t;
}
type analysis =
  | Error of string
  | Satisfiable of solution
  | Unsatisfiable of witness

type indexed_edge = { src : int; dst : int; public : edge }
exception Invalid_input of string

let invalid fmt = Printf.ksprintf (fun s -> raise (Invalid_input s)) fmt

(* Inizializzare ogni potenziale a zero equivale ad aggiungere una
   super-origine con archi di peso zero verso tutti gli eventi. *)
let feasible_potentials n edges =
  let distances = Array.make n Z.zero in
  let predecessor = Array.make n None in
  let changed = ref None in
  let pass = ref 0 in
  let running = ref true in
  while !running && !pass < n do
    incr pass;
    changed := None;
    List.iter (fun e ->
      let candidate = Z.add distances.(e.src) e.public.weight in
      if Z.lt candidate distances.(e.dst) then begin
        distances.(e.dst) <- candidate;
        predecessor.(e.dst) <- Some e;
        changed := Some e.dst
      end
    ) edges;
    if !changed = None then running := false
  done;
  match !changed with
  | None -> Ok distances
  | Some vertex ->
      let pred v =
        match predecessor.(v) with
        | Some e -> e
        | None -> failwith "Invariante interna: predecessore del ciclo assente"
      in
      let cursor = ref vertex in
      for _ = 1 to n do
        cursor := (pred !cursor).src
      done;
      let start = !cursor in
      let cycle = ref [] in
      let closed = ref false in
      while not !closed do
        let e = pred !cursor in
        cycle := e.public :: !cycle;
        cursor := e.src;
        closed := !cursor = start
      done;
      let total_weight = List.fold_left
        (fun sum e -> Z.add sum e.weight) Z.zero !cycle in
      if not (Z.lt total_weight Z.zero) then
        failwith "Invariante interna: ciclo non negativo";
      let seen = Hashtbl.create n in
      let constraint_ids = List.filter_map (fun e ->
        if Hashtbl.mem seen e.constraint_id then None
        else begin
          Hashtbl.add seen e.constraint_id ();
          Some e.constraint_id
        end
      ) !cycle in
      Stdlib.Error { cycle = !cycle; constraint_ids; total_weight }

(* Bellman-Ford da una sola sorgente; None significa irraggiungibile.
   Viene invocato solo dopo aver escluso cicli negativi. *)
let shortest_paths n edges source =
  let distances = Array.make n None in
  distances.(source) <- Some Z.zero;
  let pass = ref 0 in
  let changed = ref true in
  while !changed && !pass < n - 1 do
    incr pass;
    changed := false;
    List.iter (fun e ->
      match distances.(e.src) with
      | None -> ()
      | Some distance ->
          let candidate = Z.add distance e.public.weight in
          let improves = match distances.(e.dst) with
            | None -> true
            | Some old -> Z.lt candidate old
          in
          if improves then begin
            distances.(e.dst) <- Some candidate;
            changed := true
          end
    ) edges
  done;
  distances

let analyze ~events ~origin constraints =
  try
    let names = Array.of_list events in
    let n = Array.length names in
    let indices = Hashtbl.create (max 1 n) in
    List.iteri (fun i name ->
      if Hashtbl.mem indices name then
        invalid "Evento dichiarato più volte: %S" name;
      Hashtbl.add indices name i
    ) events;
    let index name =
      match Hashtbl.find_opt indices name with
      | Some i -> i
      | None -> invalid "Evento non dichiarato: %S" name
    in
    let origin_index = match Hashtbl.find_opt indices origin with
      | Some i -> i
      | None -> invalid "L'origine %S non è dichiarata" origin
    in
    let ids = Hashtbl.create (max 1 (List.length constraints)) in
    let reversed_edges = ref [] in
    let add id source target weight =
      let src = index source and dst = index target in
      let public = { source; target; weight; constraint_id = id } in
      reversed_edges := { src; dst; public } :: !reversed_edges
    in
    List.iter (fun c ->
      if Hashtbl.mem ids c.id then
        invalid "Identificatore di vincolo duplicato: %S" c.id;
      Hashtbl.add ids c.id ();
      let u, v, d = match c.relation with
        | Before (u, v, d) | Within (u, v, d) | Exact (u, v, d) -> u, v, d
      in
      List.iter (fun event ->
        if not (Hashtbl.mem indices event) then
          invalid "Il vincolo %S cita l'evento non dichiarato %S" c.id event
      ) [u; v];
      match c.relation with
      | Before _ -> add c.id v u (Z.neg d)
      | Within _ -> add c.id u v d
      | Exact _ ->
          add c.id u v d;
          add c.id v u (Z.neg d)
    ) constraints;
    let edges = List.rev !reversed_edges in
    match feasible_potentials n edges with
    | Stdlib.Error witness -> Unsatisfiable witness
    | Ok potentials ->
        let offset = potentials.(origin_index) in
        let assignment = List.mapi (fun i name ->
          name, Z.sub potentials.(i) offset
        ) events in
        let upper_distances = shortest_paths n edges origin_index in
        let reversed_graph = List.map (fun e ->
          { e with src = e.dst; dst = e.src }
        ) edges in
        let to_origin = shortest_paths n reversed_graph origin_index in
        let intervals = List.mapi (fun i name ->
          let lower = match to_origin.(i) with
            | None -> Neg_infinity
            | Some d -> Finite (Z.neg d)
          in
          let upper = match upper_distances.(i) with
            | None -> Pos_infinity
            | Some d -> Finite d
          in
          name, { lower; upper }
        ) events in
        Satisfiable { assignment; intervals }
  with Invalid_input message -> Error message
