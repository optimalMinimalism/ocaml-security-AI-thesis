type relation =
  | Before of string * string * Z.t
  | Within of string * string * Z.t
  | Exact of string * string * Z.t

type constraint_ = { id : string; relation : relation }
type bound = Neg_infinity | Finite of Z.t | Pos_infinity
type interval = { lower : bound; upper : bound }
type inequality = {
  constraint_id : string;
  source : string;
  target : string;
  weight : Z.t;
}
type satisfiable = {
  assignment : (string * Z.t) list;
  intervals : (string * interval) list;
}
type result = Error of string | Satisfiable of satisfiable | Unsatisfiable of inequality list

type edge = { src : int; dst : int; weight : Z.t; id : string }

exception Invalid_input of string

let analyze ~events ~origin ~constraints =
  try
    let names = Array.of_list events in
    let n = Array.length names in
    let indices = Hashtbl.create (max 1 n) in
    Array.iteri
      (fun i name ->
        if Hashtbl.mem indices name then
          raise (Invalid_input (Printf.sprintf "Duplicate event: %S" name));
        Hashtbl.add indices name i)
      names;
    let origin_index =
      match Hashtbl.find_opt indices origin with
      | Some i -> i
      | None -> raise (Invalid_input (Printf.sprintf "Undeclared origin: %S" origin))
    in
    let ids = Hashtbl.create (max 1 (List.length constraints)) in
    let index id name =
      match Hashtbl.find_opt indices name with
      | Some i -> i
      | None ->
          raise (Invalid_input
            (Printf.sprintf "Constraint %S references undeclared event %S" id name))
    in
    let edges =
      List.concat_map
        (fun { id; relation } ->
          if Hashtbl.mem ids id then
            raise (Invalid_input (Printf.sprintf "Duplicate constraint identifier: %S" id));
          Hashtbl.add ids id ();
          let u, v, d =
            match relation with
            | Before (u, v, d) | Within (u, v, d) | Exact (u, v, d) -> (u, v, d)
          in
          let ui = index id u and vi = index id v in
          let forward = { src = ui; dst = vi; weight = d; id } in
          let backward = { src = vi; dst = ui; weight = Z.neg d; id } in
          match relation with
          | Before _ -> [backward]
          | Within _ -> [forward]
          | Exact _ -> [forward; backward])
        constraints
    in
    (* Zero initialization is equivalent to adding a super-source with a
       zero-weight edge to every event. *)
    let dist = Array.make n Z.zero in
    let predecessor = Array.make n None in
    let last = ref None in
    for _pass = 1 to n do
      last := None;
      List.iter
        (fun e ->
          let candidate = Z.add dist.(e.src) e.weight in
          if Z.compare candidate dist.(e.dst) < 0 then begin
            dist.(e.dst) <- candidate;
            predecessor.(e.dst) <- Some e;
            last := Some e.dst
          end)
        edges
    done;
    match !last with
    | Some changed ->
        let pred v =
          match predecessor.(v) with
          | Some e -> e
          | None -> failwith "Internal error: missing cycle predecessor"
        in
        let vertex = ref changed in
        for _ = 1 to n do vertex := (pred !vertex).src done;
        let start = !vertex in
        let cycle = ref [] in
        let current = ref start in
        let finished = ref false in
        while not !finished do
          let e = pred !current in
          cycle := e :: !cycle;
          current := e.src;
          finished := !current = start
        done;
        Unsatisfiable
          (List.map
             (fun e ->
               { constraint_id = e.id; source = names.(e.src);
                 target = names.(e.dst); weight = e.weight })
             !cycle)
    | None ->
        let shortest reverse =
          let distances = Array.make n None in
          distances.(origin_index) <- Some Z.zero;
          for _pass = 1 to n - 1 do
            List.iter
              (fun e ->
                let src, dst = if reverse then (e.dst, e.src) else (e.src, e.dst) in
                match distances.(src) with
                | None -> ()
                | Some d ->
                    let candidate = Z.add d e.weight in
                    (match distances.(dst) with
                     | Some old when Z.compare old candidate <= 0 -> ()
                     | _ -> distances.(dst) <- Some candidate))
              edges
          done;
          distances
        in
        let from_origin = shortest false in
        let to_origin = shortest true in
        let offset = dist.(origin_index) in
        let assignment =
          Array.to_list (Array.mapi (fun i name -> (name, Z.sub dist.(i) offset)) names)
        in
        let intervals =
          Array.to_list
            (Array.mapi
               (fun i name ->
                 let lower = match to_origin.(i) with
                   | None -> Neg_infinity | Some d -> Finite (Z.neg d) in
                 let upper = match from_origin.(i) with
                   | None -> Pos_infinity | Some d -> Finite d in
                 (name, { lower; upper }))
               names)
        in
        Satisfiable { assignment; intervals }
  with Invalid_input message -> Error message
