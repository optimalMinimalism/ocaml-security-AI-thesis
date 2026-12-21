type symbol = T of string | N of string

type production = { id : int; lhs : string; rhs : symbol list }
type grammar = { start : string; productions : production list }
type lookahead = Terminal of string | End

type cell = {
  nonterminal : string;
  lookahead : lookahead;
  production_ids : int list;
}

type report = {
  nullable : string list;
  first : (string * string list) list;
  follow : (string * lookahead list) list;
  table : cell list;
  conflicts : cell list;
}

module Strings = Set.Make (String)
module Ints = Set.Make (Int)
module String_map = Map.Make (String)
module Lookahead_order = struct
  type t = lookahead
  let compare a b =
    match a, b with
    | Terminal x, Terminal y -> String.compare x y
    | Terminal _, End -> -1
    | End, Terminal _ -> 1
    | End, End -> 0
end
module Lookaheads = Set.Make (Lookahead_order)
module Cell_order = struct
  type t = string * lookahead
  let compare (a, x) (b, y) =
    let c = String.compare a b in
    if c <> 0 then c else Lookahead_order.compare x y
end
module Cells = Map.Make (Cell_order)

let analyze grammar =
  let declared =
    List.fold_left (fun s p -> Strings.add p.lhs s) Strings.empty grammar.productions
  in
  let referenced =
    List.fold_left (fun s p ->
      List.fold_left (fun s -> function
        | T _ -> s
        | N n -> Strings.add n s) s p.rhs) Strings.empty grammar.productions
  in
  let _, duplicates =
    List.fold_left (fun (seen, duplicates) p ->
      if Ints.mem p.id seen then (seen, Ints.add p.id duplicates)
      else (Ints.add p.id seen, duplicates)) (Ints.empty, Ints.empty) grammar.productions
  in
  let errors =
    (if Strings.mem grammar.start declared then []
     else [Printf.sprintf "Simbolo iniziale assente: %S" grammar.start])
    @ List.map (fun n -> Printf.sprintf "Non terminale senza produzioni: %S" n)
        (Strings.elements (Strings.diff referenced declared))
    @ List.map (fun id -> Printf.sprintf "Identificativo di produzione duplicato: %d" id)
        (Ints.elements duplicates)
  in
  if errors <> [] then Error errors else begin
    let empty_first = Strings.fold (fun n m -> String_map.add n Strings.empty m) declared String_map.empty in
    let rec sequence nullable first = function
      | [] -> (Strings.empty, true)
      | T t :: _ -> (Strings.singleton t, false)
      | N n :: rest ->
          let head = String_map.find n first in
          if Strings.mem n nullable then
            let tail, is_nullable = sequence nullable first rest in
            (Strings.union head tail, is_nullable)
          else (head, false)
    in
    let rec first_fixed nullable first =
      let nullable', first' = List.fold_left (fun (ns, fs) p ->
        let terminals, empty = sequence ns fs p.rhs in
        let ns = if empty then Strings.add p.lhs ns else ns in
        let fs = String_map.update p.lhs (function
          | Some old -> Some (Strings.union old terminals)
          | None -> assert false) fs in
        (ns, fs)) (nullable, first) grammar.productions in
      if Strings.equal nullable nullable' && String_map.equal Strings.equal first first'
      then (nullable', first') else first_fixed nullable' first'
    in
    let nullable, first = first_fixed Strings.empty empty_first in
    let follow = Strings.fold (fun n m -> String_map.add n Lookaheads.empty m) declared String_map.empty in
    let follow = String_map.add grammar.start (Lookaheads.singleton End) follow in
    let rec follow_fixed follow =
      let next = List.fold_left (fun acc p ->
        let rec visit acc = function
          | [] -> acc
          | T _ :: rest -> visit acc rest
          | N n :: rest ->
              let terminals, empty = sequence nullable first rest in
              let additions = Strings.fold (fun t s -> Lookaheads.add (Terminal t) s) terminals Lookaheads.empty in
              let additions = if empty then Lookaheads.union additions (String_map.find p.lhs acc) else additions in
              let acc = String_map.update n (function
                | Some old -> Some (Lookaheads.union old additions)
                | None -> assert false) acc in
              visit acc rest
        in visit acc p.rhs) follow grammar.productions in
      if String_map.equal Lookaheads.equal follow next then next else follow_fixed next
    in
    let follow = follow_fixed follow in
    let table = List.fold_left (fun table p ->
      let terminals, empty = sequence nullable first p.rhs in
      let predictions = Strings.fold (fun t s -> Lookaheads.add (Terminal t) s) terminals Lookaheads.empty in
      let predictions = if empty then Lookaheads.union predictions (String_map.find p.lhs follow) else predictions in
      Lookaheads.fold (fun lookahead table ->
        Cells.update (p.lhs, lookahead) (function
          | None -> Some (Ints.singleton p.id)
          | Some ids -> Some (Ints.add p.id ids)) table) predictions table
    ) Cells.empty grammar.productions in
    let table = Cells.bindings table |> List.map (fun ((nonterminal, lookahead), ids) ->
      { nonterminal; lookahead; production_ids = Ints.elements ids }) in
    Ok {
      nullable = Strings.elements nullable;
      first = String_map.bindings first |> List.map (fun (n, s) -> n, Strings.elements s);
      follow = String_map.bindings follow |> List.map (fun (n, s) -> n, Lookaheads.elements s);
      conflicts = List.filter (fun cell -> List.length cell.production_ids >= 2) table;
      table;
    }
  end
