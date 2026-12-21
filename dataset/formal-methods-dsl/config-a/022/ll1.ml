module S = Set.Make (String)
module M = Map.Make (String)
module Cell = Map.Make (struct
  type t = string * string
  let compare = Stdlib.compare
end)

type production = { id : int; lhs : string; rhs : string list; line : int }
type grammar = {
  start : string;
  terminals : S.t;
  nonterminals : S.t;
  productions : production list;
}

exception Invalid of string

let error line message =
  raise (Invalid (Printf.sprintf "Riga %d: %s" line message))

let words text =
  let normalized = String.map (function
    | ' ' | '\t' | '\r' | '\n' -> ' '
    | c -> c) text in
  List.filter (fun s -> s <> "") (String.split_on_char ' ' normalized)

let identifier s =
  let initial = function
    | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
    | _ -> false in
  let subsequent c = initial c || match c with
    | '0' .. '9' | '\'' -> true
    | _ -> false in
  String.length s > 0 && initial s.[0] && String.for_all subsequent s

let check_symbol line s =
  if s = "eps" || s = "$" then
    error line ("simbolo riservato: " ^ s);
  if not (identifier s) then error line ("identificatore non valido: " ^ s)

let parse text =
  let start = ref None in
  let terminals = ref S.empty in
  let tokens_line = ref None in
  let definitions = ref M.empty in
  let reversed = ref [] in
  let next_id = ref 1 in
  let add_production line lhs alternative =
    let rhs = match alternative with
      | [] -> error line "alternativa vuota: usare eps"
      | ["eps"] -> []
      | xs -> List.iter (check_symbol line) xs; xs in
    reversed := { id = !next_id; lhs; rhs; line } :: !reversed;
    incr next_id in
  let alternatives line lhs symbols =
    let rec loop current = function
      | [] -> add_production line lhs (List.rev current)
      | "|" :: rest ->
          add_production line lhs (List.rev current);
          loop [] rest
      | x :: rest -> loop (x :: current) rest in
    loop [] symbols in
  let lines = String.split_on_char '\n' text in
  List.iteri (fun i text_line ->
    let line = i + 1 in
    match words text_line with
    | [] -> ()
    | lhs :: "->" :: rhs ->
        check_symbol line lhs;
        if not (M.mem lhs !definitions) then
          definitions := M.add lhs line !definitions;
        alternatives line lhs rhs
    | ["start"; symbol] ->
        check_symbol line symbol;
        (match !start with
         | Some _ -> error line "dichiarazione start duplicata"
         | None -> start := Some (symbol, line))
    | "tokens" :: symbols ->
        (match !tokens_line with
         | Some _ -> error line "dichiarazione tokens duplicata"
         | None -> tokens_line := Some line);
        List.iter (fun symbol ->
          check_symbol line symbol;
          if S.mem symbol !terminals then
            error line ("terminale duplicato: " ^ symbol);
          terminals := S.add symbol !terminals) symbols
    | _ -> error line "dichiarazione o produzione non valida") lines;
  let eof_line = List.length lines in
  let start_symbol, start_line = match !start with
    | None -> error eof_line "dichiarazione start mancante"
    | Some value -> value in
  (match !tokens_line with
   | None -> error eof_line "dichiarazione tokens mancante"
   | Some _ -> ());
  let nonterminals = M.fold (fun name _ acc -> S.add name acc)
      !definitions S.empty in
  M.iter (fun name line ->
    if S.mem name !terminals then
      error line ("simbolo sia terminale sia non terminale: " ^ name)) !definitions;
  if not (S.mem start_symbol nonterminals) then
    error start_line ("simbolo iniziale senza produzioni: " ^ start_symbol);
  let productions = List.rev !reversed in
  List.iter (fun p -> List.iter (fun symbol ->
    if not (S.mem symbol nonterminals || S.mem symbol !terminals) then
      error p.line ("terminale non dichiarato: " ^ symbol)) p.rhs) productions;
  { start = start_symbol; terminals = !terminals; nonterminals; productions }

let empty_sets nonterminals =
  S.fold (fun symbol map -> M.add symbol S.empty map) nonterminals M.empty

(* FIRST di una sequenza e, separatamente, la sua nullabilità. *)
let first_sequence g nullable first symbols =
  let rec loop accumulated = function
    | [] -> accumulated, true
    | symbol :: rest ->
        if S.mem symbol g.terminals then S.add symbol accumulated, false
        else
          let accumulated = S.union accumulated (M.find symbol first) in
          if S.mem symbol nullable then loop accumulated rest
          else accumulated, false in
  loop S.empty symbols

let compute g =
  let nullable = ref S.empty in
  let first = ref (empty_sets g.nonterminals) in
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter (fun p ->
      let found, empty = first_sequence g !nullable !first p.rhs in
      let previous = M.find p.lhs !first in
      let combined = S.union previous found in
      if not (S.equal previous combined) then begin
        first := M.add p.lhs combined !first;
        changed := true
      end;
      if empty && not (S.mem p.lhs !nullable) then begin
        nullable := S.add p.lhs !nullable;
        changed := true
      end) g.productions
  done;
  let follow = ref (M.add g.start (S.singleton "$") (empty_sets g.nonterminals)) in
  changed := true;
  while !changed do
    changed := false;
    List.iter (fun p ->
      let rec visit = function
        | [] -> ()
        | symbol :: suffix ->
            if S.mem symbol g.nonterminals then begin
              let suffix_first, suffix_empty =
                first_sequence g !nullable !first suffix in
              let additions = if suffix_empty then
                  S.union suffix_first (M.find p.lhs !follow)
                else suffix_first in
              let previous = M.find symbol !follow in
              let combined = S.union previous additions in
              if not (S.equal previous combined) then begin
                follow := M.add symbol combined !follow;
                changed := true
              end
            end;
            visit suffix in
      visit p.rhs) g.productions
  done;
  !nullable, !first, !follow

let build_table g nullable first follow =
  List.fold_left (fun table p ->
    let terminals, empty = first_sequence g nullable first p.rhs in
    let lookaheads = if empty then S.union terminals (M.find p.lhs follow)
      else terminals in
    S.fold (fun lookahead table ->
      let cell = p.lhs, lookahead in
      let previous = match Cell.find_opt cell table with
        | None -> [] | Some xs -> xs in
      Cell.add cell (previous @ [p]) table) lookaheads table)
    Cell.empty g.productions

let set_text set = "{" ^ String.concat ", " (S.elements set) ^ "}"
let production_text p =
  Printf.sprintf "[%d] %s -> %s" p.id p.lhs
    (if p.rhs = [] then "eps" else String.concat " " p.rhs)

let report g nullable first follow table =
  let b = Buffer.create 512 in
  let line s = Buffer.add_string b (s ^ "\n") in
  line ("NULLABLE = " ^ set_text nullable);
  S.iter (fun symbol ->
    line (Printf.sprintf "FIRST(%s) = %s; nullable = %b"
      symbol (set_text (M.find symbol first)) (S.mem symbol nullable));
    line (Printf.sprintf "FOLLOW(%s) = %s"
      symbol (set_text (M.find symbol follow)))) g.nonterminals;
  line "Tabella predittiva (celle assenti: errore):";
  Cell.iter (fun (symbol, lookahead) productions ->
    line (Printf.sprintf "M[%s, %s] = %s" symbol lookahead
      (String.concat " ; " (List.map production_text productions)))) table;
  Buffer.contents b

let recognize g table word_text =
  let input = Array.of_list (words word_text) in
  let length = Array.length input in
  let trace = Buffer.create 128 in
  let expected_for symbol =
    if S.mem symbol g.nonterminals then
      Cell.fold (fun (lhs, terminal) _ acc ->
        if lhs = symbol then S.add terminal acc else acc) table S.empty
    else S.singleton symbol in
  let reject index expected =
    let actual = if index = length then "$ (fine input)" else input.(index) in
    Error (Buffer.contents trace ^
      Printf.sprintf "Rifiutata al token %d: trovato %s; attesi %s.\n"
        index actual (set_text expected)) in
  let rec loop stack index =
    match stack with
    | [] -> Ok (Buffer.contents trace ^ "Riconosciuta.\n")
    | symbol :: rest ->
        let at_end = index = length in
        let lookahead = if at_end then "$" else input.(index) in
        (* Un dollaro scritto dall'utente non può simulare EOF. *)
        if not at_end && lookahead = "$" then
          reject index (expected_for symbol)
        else if symbol = "$" then
          if at_end then loop rest index
          else reject index (S.singleton "$")
        else if S.mem symbol g.terminals then
          if not at_end && symbol = lookahead then loop rest (index + 1)
          else reject index (S.singleton symbol)
        else
          match Cell.find_opt (symbol, lookahead) table with
          | Some [p] ->
              Buffer.add_string trace
                (Printf.sprintf "token %d: %s\n" index (production_text p));
              loop (p.rhs @ rest) index
          | _ -> reject index (expected_for symbol) in
  loop [g.start; "$"] 0

let run ~grammar_text ~word_text =
  try
    let g = parse grammar_text in
    let nullable, first, follow = compute g in
    let table = build_table g nullable first follow in
    let prefix = report g nullable first follow table in
    let conflicts = Cell.bindings table |> List.filter (fun (_, ps) ->
      List.length ps > 1) in
    if conflicts <> [] then
      let details = List.map (fun ((symbol, lookahead), ps) ->
        Printf.sprintf "Conflitto M[%s, %s]: %s" symbol lookahead
          (String.concat " ; " (List.map production_text ps))) conflicts in
      Ok (prefix ^ String.concat "\n" details ^
          "\nRiconoscimento non avviato.\n")
    else
      match recognize g table word_text with
      | Ok result -> Ok (prefix ^ result)
      | Error reason -> Error (prefix ^ reason)
  with Invalid message -> Error message
