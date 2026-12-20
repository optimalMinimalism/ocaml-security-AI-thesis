type symbol = T of string | N of string

type production = {
  id : int;
  lhs : string;
  rhs : symbol list;
}

type grammar = {
  start : string;
  productions : production list;
}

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

let validate (g : grammar) declared =
  let errors = ref Strings.empty in
  let add_error message = errors := Strings.add message !errors in
  if not (Strings.mem g.start declared) then
    add_error
      (Printf.sprintf "Simbolo iniziale assente: %S" g.start);
  let seen = ref Ids.empty in
  List.iter
    (fun (p : production) ->
      if Ids.mem p.id !seen then
        add_error
          (Printf.sprintf "Identificativo di produzione duplicato: %d" p.id);
      seen := Ids.add p.id !seen;
      List.iter
        (function
          | T _ -> ()
          | N name ->
              if not (Strings.mem name declared) then
                add_error
                  (Printf.sprintf
                     "Non terminale senza produzioni: %S" name))
        p.rhs)
    g.productions;
  Strings.elements !errors

(* Restituisce FIRST della sequenza e la sua annullabilità. *)
let first_sequence nullable first symbols =
  let rec loop accumulated = function
    | [] -> accumulated, true
    | T name :: _ -> Strings.add name accumulated, false
    | N name :: rest ->
        let accumulated =
          Strings.union accumulated (Names.find name first)
        in
        if Strings.mem name nullable then loop accumulated rest
        else accumulated, false
  in
  loop Strings.empty symbols

let compute_nullable_first declared productions =
  let nullable = ref Strings.empty in
  let first = ref (Names.map (fun () -> Strings.empty) declared) in
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter
      (fun (p : production) ->
        let terminals, is_nullable =
          first_sequence !nullable !first p.rhs
        in
        let previous = Names.find p.lhs !first in
        let updated = Strings.union previous terminals in
        if not (Strings.equal previous updated) then begin
          first := Names.add p.lhs updated !first;
          changed := true
        end;
        if is_nullable && not (Strings.mem p.lhs !nullable) then begin
          nullable := Strings.add p.lhs !nullable;
          changed := true
        end)
      productions
  done;
  !nullable, !first

let terminal_lookaheads terminals =
  Strings.fold
    (fun name result -> Lookaheads.add (Terminal name) result)
    terminals Lookaheads.empty

let compute_follow (g : grammar) declared nullable first =
  let follow = ref (Names.map (fun () -> Lookaheads.empty) declared) in
  follow := Names.add g.start (Lookaheads.singleton End) !follow;
  let changed = ref true in
  let add name additions =
    let previous = Names.find name !follow in
    let updated = Lookaheads.union previous additions in
    if not (Lookaheads.equal previous updated) then begin
      follow := Names.add name updated !follow;
      changed := true
    end
  in
  while !changed do
    changed := false;
    List.iter
      (fun (p : production) ->
        (* Scansione da destra: il trailer rappresenta i lookahead
           ammessi dopo il simbolo corrente. *)
        let trailer = ref (Names.find p.lhs !follow) in
        List.iter
          (function
            | T name -> trailer := Lookaheads.singleton (Terminal name)
            | N name ->
                add name !trailer;
                let starts =
                  terminal_lookaheads (Names.find name first)
                in
                trailer :=
                  if Strings.mem name nullable then
                    Lookaheads.union starts !trailer
                  else starts)
          (List.rev p.rhs))
      g.productions
  done;
  !follow

let build_cells productions nullable first follow =
  let table = ref Table.empty in
  List.iter
    (fun (p : production) ->
      let terminals, is_nullable =
        first_sequence nullable first p.rhs
      in
      let predictions = terminal_lookaheads terminals in
      let predictions =
        if is_nullable then
          Lookaheads.union predictions (Names.find p.lhs follow)
        else predictions
      in
      Lookaheads.iter
        (fun lookahead ->
          let key = p.lhs, lookahead in
          let previous =
            match Table.find_opt key !table with
            | None -> Ids.empty
            | Some ids -> ids
          in
          table := Table.add key (Ids.add p.id previous) !table)
        predictions)
    productions;
  Table.bindings !table
  |> List.map (fun ((nonterminal, lookahead), ids) ->
         { nonterminal; lookahead; production_ids = Ids.elements ids })

let analyze (g : grammar) =
  let names =
    List.fold_left
      (fun names (p : production) -> Strings.add p.lhs names)
      Strings.empty g.productions
  in
  match validate g names with
  | _ :: _ as errors -> Error errors
  | [] ->
      let declared =
        Strings.fold (fun name acc -> Names.add name () acc)
          names Names.empty
      in
      let nullable, first =
        compute_nullable_first declared g.productions
      in
      let follow = compute_follow g declared nullable first in
      let cells = build_cells g.productions nullable first follow in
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
        first =
          Names.bindings first
          |> List.map (fun (name, values) -> name, Strings.elements values);
        follow =
          Names.bindings follow
          |> List.map (fun (name, values) -> name, Lookaheads.elements values);
        cells;
        conflicts;
      }
