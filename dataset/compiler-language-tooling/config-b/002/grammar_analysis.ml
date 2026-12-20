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
  cells : cell list;
  conflicts : cell list;
}

module Strings = Set.Make (String)
module Names = Map.Make (String)
module Ids = Set.Make (Int)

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

module Table = Map.Make (Cell_order)

let rec fixed_point equal step value =
  let next = step value in
  if equal value next then next else fixed_point equal step next

let validate (grammar : grammar) =
  let declared =
    List.fold_left
      (fun names (p : production) -> Strings.add p.lhs names)
      Strings.empty grammar.productions
  in
  let errors = ref Strings.empty in
  let error message = errors := Strings.add message !errors in
  if not (Strings.mem grammar.start declared) then
    error (Printf.sprintf "Simbolo iniziale non dichiarato: %S" grammar.start);
  let seen = ref Ids.empty in
  List.iter
    (fun (p : production) ->
      if Ids.mem p.id !seen then
        error (Printf.sprintf "Identificativo di produzione duplicato: %d" p.id);
      seen := Ids.add p.id !seen;
      List.iter
        (function
          | N name when not (Strings.mem name declared) ->
              error (Printf.sprintf "Non terminale senza produzioni: %S" name)
          | T _ | N _ -> ())
        p.rhs)
    grammar.productions;
  declared, Strings.elements !errors

let sequence_nullable nullable rhs =
  List.for_all
    (function T _ -> false | N name -> Strings.mem name nullable)
    rhs

(* FIRST di una sequenza, senza epsilon. *)
let sequence_first nullable first rhs =
  let rec loop accumulated = function
    | [] -> accumulated
    | T name :: _ -> Strings.add name accumulated
    | N name :: rest ->
        let accumulated =
          Strings.union accumulated (Names.find name first)
        in
        if Strings.mem name nullable then loop accumulated rest
        else accumulated
  in
  loop Strings.empty rhs

let terminal_lookaheads terminals =
  Strings.fold
    (fun name result -> Lookaheads.add (Terminal name) result)
    terminals Lookaheads.empty

let analyze (grammar : grammar) =
  let declared, errors = validate grammar in
  match errors with
  | _ :: _ -> Error errors
  | [] ->
      let nullable =
        fixed_point Strings.equal
          (fun current ->
            List.fold_left
              (fun result (p : production) ->
                if sequence_nullable current p.rhs then
                  Strings.add p.lhs result
                else result)
              current grammar.productions)
          Strings.empty
      in
      let empty_first =
        Strings.fold
          (fun name result -> Names.add name Strings.empty result)
          declared Names.empty
      in
      let first =
        fixed_point (Names.equal Strings.equal)
          (fun current ->
            List.fold_left
              (fun result (p : production) ->
                let contribution = sequence_first nullable current p.rhs in
                Names.add p.lhs
                  (Strings.union (Names.find p.lhs result) contribution)
                  result)
              current grammar.productions)
          empty_first
      in
      let initial_follow =
        Strings.fold
          (fun name result -> Names.add name Lookaheads.empty result)
          declared Names.empty
        |> Names.add grammar.start (Lookaheads.singleton End)
      in
      let follow =
        fixed_point (Names.equal Lookaheads.equal)
          (fun current ->
            let result = ref current in
            List.iter
              (fun (p : production) ->
                let rec visit = function
                  | [] -> ()
                  | T _ :: rest -> visit rest
                  | N name :: rest ->
                      let contribution =
                        terminal_lookaheads (sequence_first nullable first rest)
                      in
                      let contribution =
                        if sequence_nullable nullable rest then
                          Lookaheads.union contribution
                            (Names.find p.lhs !result)
                        else contribution
                      in
                      result := Names.add name
                        (Lookaheads.union (Names.find name !result) contribution)
                        !result;
                      visit rest
                in
                visit p.rhs)
              grammar.productions;
            !result)
          initial_follow
      in
      let table =
        List.fold_left
          (fun table (p : production) ->
            let predictions =
              terminal_lookaheads (sequence_first nullable first p.rhs)
            in
            let predictions =
              if sequence_nullable nullable p.rhs then
                Lookaheads.union predictions (Names.find p.lhs follow)
              else predictions
            in
            Lookaheads.fold
              (fun lookahead table ->
                let key = p.lhs, lookahead in
                let existing =
                  match Table.find_opt key table with
                  | None -> Ids.empty
                  | Some ids -> ids
                in
                Table.add key (Ids.add p.id existing) table)
              predictions table)
          Table.empty grammar.productions
      in
      let cells =
        List.map
          (fun ((nonterminal, lookahead), ids) ->
            { nonterminal; lookahead; production_ids = Ids.elements ids })
          (Table.bindings table)
      in
      let conflicts =
        List.filter
          (fun cell ->
            match cell.production_ids with
            | _ :: _ :: _ -> true
            | _ -> false)
          cells
      in
      Ok {
        nullable = Strings.elements nullable;
        first = List.map (fun (n, s) -> n, Strings.elements s)
          (Names.bindings first);
        follow = List.map (fun (n, s) -> n, Lookaheads.elements s)
          (Names.bindings follow);
        cells;
        conflicts;
      }
