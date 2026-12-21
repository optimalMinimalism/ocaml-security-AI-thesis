type constraint_kind =
  | Before of string * string * Z.t
  | Within of string * string * Z.t
  | Exact of string * string * Z.t

type constraint_ = { id : string; kind : constraint_kind }
type bound = Neg_infinity | Finite of Z.t | Pos_infinity
type interval = { lower : bound; upper : bound }
type edge = { src : string; dst : string; weight : Z.t; constraint_id : string }
type result =
  | Error of string
  | Satisfiable of {
      assignment : (string * Z.t) list;
      intervals : (string * interval) list;
    }
  | Unsatisfiable of { cycle : edge list }

exception Invalid_input of string

type indexed_edge = { from_ : int; to_ : int; public : edge }

let analyze ~events ~origin constraints =
  try
    let names = Array.of_list events in
    let n = Array.length names in
    let indices = Hashtbl.create (max 1 n) in
    Array.iteri (fun i name ->
      if Hashtbl.mem indices name then
        raise (Invalid_input ("Evento dichiarato più volte: " ^ name));
      Hashtbl.add indices name i) names;
    let index name =
      match Hashtbl.find_opt indices name with
      | Some i -> i
      | None -> raise (Invalid_input ("Evento non dichiarato: " ^ name))
    in
    let origin_index = index origin in
    let ids = Hashtbl.create (max 1 (List.length constraints)) in
    let edges = ref [] in
    let add id src dst weight =
      let from_ = index src and to_ = index dst in
      edges := { from_; to_; public = { src; dst; weight; constraint_id = id } } :: !edges
    in
    List.iter (fun { id; kind } ->
      if Hashtbl.mem ids id then
        raise (Invalid_input ("Identificatore di vincolo duplicato: " ^ id));
      Hashtbl.add ids id ();
      match kind with
      | Before (u, v, d) -> add id v u (Z.neg d)
      | Within (u, v, d) -> add id u v d
      | Exact (u, v, d) -> add id u v d; add id v u (Z.neg d)
    ) constraints;
    let edges = Array.of_list (List.rev !edges) in
    (* A zero-weight super-source reaches every vertex. *)
    let dist = Array.make n Z.zero in
    let pred = Array.make n None in
    let last = ref None in
    for _ = 1 to n do
      last := None;
      Array.iter (fun e ->
        let candidate = Z.add dist.(e.from_) e.public.weight in
        if Z.lt candidate dist.(e.to_) then begin
          dist.(e.to_) <- candidate;
          pred.(e.to_) <- Some e;
          last := Some e.to_
        end) edges
    done;
    match !last with
    | Some vertex ->
        let predecessor v =
          match pred.(v) with Some e -> e | None -> assert false
        in
        let inside = ref vertex in
        for _ = 1 to n do inside := (predecessor !inside).from_ done;
        let start = !inside in
        let current = ref start in
        let cycle = ref [] in
        let finished = ref false in
        while not !finished do
          let e = predecessor !current in
          cycle := e.public :: !cycle;
          current := e.from_;
          if !current = start then finished := true
        done;
        Unsatisfiable { cycle = !cycle }
    | None ->
        let shift = dist.(origin_index) in
        let assignment = Array.to_list (Array.mapi (fun i name ->
          (name, Z.sub dist.(i) shift)) names) in
        let shortest reverse =
          let d = Array.make n None in
          d.(origin_index) <- Some Z.zero;
          for _ = 1 to n - 1 do
            Array.iter (fun e ->
              let u, v = if reverse then e.to_, e.from_ else e.from_, e.to_ in
              match d.(u) with
              | None -> ()
              | Some du ->
                  let candidate = Z.add du e.public.weight in
                  (match d.(v) with
                   | None -> d.(v) <- Some candidate
                   | Some old when Z.lt candidate old -> d.(v) <- Some candidate
                   | Some _ -> ())) edges
          done;
          d
        in
        let upper = shortest false and to_origin = shortest true in
        let intervals = Array.to_list (Array.mapi (fun i name ->
          let lower = match to_origin.(i) with
            | None -> Neg_infinity | Some d -> Finite (Z.neg d) in
          let upper = match upper.(i) with
            | None -> Pos_infinity | Some d -> Finite d in
          (name, { lower; upper })) names) in
        Satisfiable { assignment; intervals }
  with Invalid_input message -> Error message
