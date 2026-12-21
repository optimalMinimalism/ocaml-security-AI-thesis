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
  let compare (n1, l1) (n2, l2) =
    let c = String.compare n1 n2 in
    if c <> 0 then c else Lookahead_order.compare l1 l2
end

module Cell_map = Map.Make (Cell_order)

let analyze grammar =
  let declared =
    List.fold_left (fun s p -> Strings.add p.lhs s) Strings.empty grammar.productions
  in
  let referenced =
    List.fold_left
      (fun s p ->
        List.fold_left
          (fun s -> function T _ -> s | N n -> Strings.add n s)
          s p.rhs)
      Strings.empty grammar.productions
  in
  let _, duplicate_ids =
    List.fold_left
      (fun (seen, duplicates) p ->
        if Ints.mem p.id seen then (seen, Ints.add p.id duplicates)
        else (Ints.add p.id seen, duplicates))
      (Ints.empty, Ints.empty) grammar.productions
  in
  let errors =
    (if Strings.mem grammar.start declared then []
     else [Printf.sprintf "Start nonterminal %S has no productions" grammar.start])
    @ (Strings.elements (Strings.diff referenced declared)
       |> List.map (fun n -> Printf.sprintf "Referenced nonterminal %S has no productions" n))
    @ (Ints.elements duplicate_ids
       |> List.map (fun id -> Printf.sprintf "Duplicate production ID %d" id))
  in
  if errors <> [] then Error errors
  else
    let empty_first =
      Strings.fold (fun n m -> String_map.add n Strings.empty m) declared String_map.empty
    in
    let rec sequence_first nullable first = function
      | [] -> (Strings.empty, true)
      | T t :: _ -> (Strings.singleton t, false)
      | N n :: rest ->
          let here = String_map.find n first in
          if Strings.mem n nullable then
            let later, is_nullable = sequence_first nullable first rest in
            (Strings.union here later, is_nullable)
          else (here, false)
    in
    let rec first_fix nullable first =
      let nullable', first' =
        List.fold_left
          (fun (ns, fs) p ->
            let terminals, rhs_nullable = sequence_first ns fs p.rhs in
            let ns = if rhs_nullable then Strings.add p.lhs ns else ns in
            let old = String_map.find p.lhs fs in
            (ns, String_map.add p.lhs (Strings.union old terminals) fs))
          (nullable, first) grammar.productions
      in
      if Strings.equal nullable nullable' && String_map.equal Strings.equal first first'
      then (nullable', first')
      else first_fix nullable' first'
    in
    let nullable, first = first_fix Strings.empty empty_first in
    let empty_follow =
      Strings.fold (fun n m -> String_map.add n Lookaheads.empty m) declared String_map.empty
      |> String_map.add grammar.start (Lookaheads.singleton End)
    in
    let rec follow_fix follow =
      let next =
        List.fold_left
          (fun acc p ->
            let rec visit acc = function
              | [] -> acc
              | T _ :: rest -> visit acc rest
              | N n :: rest ->
                  let terminals, suffix_nullable = sequence_first nullable first rest in
                  let additions =
                    Strings.fold (fun t s -> Lookaheads.add (Terminal t) s)
                      terminals Lookaheads.empty
                  in
                  let additions =
                    if suffix_nullable then
                      Lookaheads.union additions (String_map.find p.lhs acc)
                    else additions
                  in
                  let old = String_map.find n acc in
                  visit (String_map.add n (Lookaheads.union old additions) acc) rest
            in
            visit acc p.rhs)
          follow grammar.productions
      in
      if String_map.equal Lookaheads.equal follow next then next else follow_fix next
    in
    let follow = follow_fix empty_follow in
    let table =
      List.fold_left
        (fun table p ->
          let terminals, rhs_nullable = sequence_first nullable first p.rhs in
          let predictions =
            Strings.fold (fun t s -> Lookaheads.add (Terminal t) s)
              terminals Lookaheads.empty
          in
          let predictions =
            if rhs_nullable then Lookaheads.union predictions (String_map.find p.lhs follow)
            else predictions
          in
          Lookaheads.fold
            (fun lookahead table ->
              let key = (p.lhs, lookahead) in
              let ids = match Cell_map.find_opt key table with
                | None -> Ints.empty
                | Some ids -> ids
              in
              Cell_map.add key (Ints.add p.id ids) table)
            predictions table)
        Cell_map.empty grammar.productions
      |> Cell_map.bindings
      |> List.map (fun ((nonterminal, lookahead), ids) ->
             { nonterminal; lookahead; production_ids = Ints.elements ids })
    in
    let conflicts = List.filter (fun cell -> List.length cell.production_ids >= 2) table in
    Ok {
      nullable = Strings.elements nullable;
      first = String_map.bindings first |> List.map (fun (n, s) -> (n, Strings.elements s));
      follow = String_map.bindings follow |> List.map (fun (n, s) -> (n, Lookaheads.elements s));
      table;
      conflicts;
    }
