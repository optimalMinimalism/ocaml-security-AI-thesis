module SS = Set.Make (String)
module SM = Map.Make (String)
module Cell = struct
  type t = string * string
  let compare (a, x) (b, y) =
    let c = String.compare a b in
    if c <> 0 then c else String.compare x y
end
module TM = Map.Make (Cell)

type production = {
  id : int;
  line : int;
  lhs : string;
  rhs : string list;
}

type grammar = {
  start : string;
  terminals : SS.t;
  nonterminals : SS.t;
  productions : production list;
}

type analysis = {
  nullable : SS.t;
  first : SS.t SM.t;
  follow : SS.t SM.t;
  table : production list TM.t;
}

exception Grammar_error of int * string

let fail line message = raise (Grammar_error (line, message))

let words text =
  let is_space = function
    | ' ' | '\t' | '\r' | '\n' | '\012' -> true
    | _ -> false
  in
  let n = String.length text in
  let rec skip i =
    if i < n && is_space text.[i] then skip (i + 1) else i
  in
  let rec stop i =
    if i < n && not (is_space text.[i]) then stop (i + 1) else i
  in
  let rec loop i acc =
    let i = skip i in
    if i = n then List.rev acc
    else
      let j = stop i in
      loop j (String.sub text i (j - i) :: acc)
  in
  loop 0 []

let valid_identifier name =
  let initial = function
    | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
    | _ -> false
  in
  let subsequent = function
    | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' | '\'' -> true
    | _ -> false
  in
  String.length name > 0 && initial name.[0]
  && String.for_all subsequent name && name <> "eps"

let check_identifier line name =
  if not (valid_identifier name) then
    fail line (Printf.sprintf "identificatore non valido o riservato: %S" name)

let alternatives line symbols =
  let finish acc =
    match List.rev acc with
    | [] -> fail line "alternativa vuota: usare eps"
    | ["eps"] -> []
    | xs ->
        if List.mem "eps" xs then
          fail line "eps deve essere l'intera alternativa";
        List.iter (check_identifier line) xs;
        xs
  in
  let rec loop current result = function
    | [] -> List.rev (finish current :: result)
    | "|" :: rest -> loop [] (finish current :: result) rest
    | symbol :: rest -> loop (symbol :: current) result rest
  in
  loop [] [] symbols

let parse text =
  let lines = String.split_on_char '\n' text in
  let start = ref None in
  let terminals = ref None in
  let declarations = ref [] in
  let productions = ref [] in
  let next_id = ref 1 in
  List.iteri
    (fun index text ->
      let line = index + 1 in
      match words text with
      | [] -> ()
      | lhs :: "->" :: rhs ->
          check_identifier line lhs;
          List.iter
            (fun rhs ->
              let p = { id = !next_id; line; lhs; rhs } in
              incr next_id;
              productions := p :: !productions)
            (alternatives line rhs)
      | ["start"; symbol] ->
          check_identifier line symbol;
          (match !start with
           | Some _ -> fail line "dichiarazione start duplicata"
           | None -> start := Some (symbol, line));
          declarations := (symbol, line) :: !declarations
      | "tokens" :: symbols ->
          (match !terminals with
           | Some _ -> fail line "dichiarazione tokens duplicata"
           | None -> ());
          let set = List.fold_left
            (fun set symbol ->
              check_identifier line symbol;
              if SS.mem symbol set then
                fail line ("terminale duplicato: " ^ symbol);
              declarations := (symbol, line) :: !declarations;
              SS.add symbol set)
            SS.empty symbols
          in
          terminals := Some set
      | _ -> fail line "attesa una dichiarazione start/tokens o una produzione A -> ...")
    lines;
  let missing_line = List.length lines + 1 in
  let start_symbol, start_line =
    match !start with
    | Some value -> value
    | None -> fail missing_line "dichiarazione start mancante"
  in
  let terminals = match !terminals with
    | Some set -> set
    | None -> fail missing_line "dichiarazione tokens mancante"
  in
  let productions = List.rev !productions in
  let nonterminals = List.fold_left
    (fun set p -> SS.add p.lhs set) SS.empty productions
  in
  List.iter
    (fun (symbol, line) ->
      if SS.mem symbol terminals && SS.mem symbol nonterminals then
        fail line ("simbolo sia terminale sia non terminale: " ^ symbol))
    (List.rev !declarations);
  List.iter
    (fun p ->
      if SS.mem p.lhs terminals then
        fail p.line ("simbolo sia terminale sia non terminale: " ^ p.lhs);
      List.iter
        (fun symbol ->
          if not (SS.mem symbol terminals || SS.mem symbol nonterminals) then
            fail p.line ("simbolo non dichiarato: " ^ symbol))
        p.rhs)
    productions;
  if not (SS.mem start_symbol nonterminals) then
    fail start_line ("il simbolo iniziale non ha produzioni: " ^ start_symbol);
  { start = start_symbol; terminals; nonterminals; productions }

let empty_sets nonterminals =
  SS.fold (fun symbol map -> SM.add symbol SS.empty map) nonterminals SM.empty

let first_sequence grammar nullable first symbols =
  let rec loop accumulated = function
    | [] -> accumulated, true
    | symbol :: rest ->
        if SS.mem symbol grammar.terminals then
          SS.add symbol accumulated, false
        else
          let accumulated = SS.union accumulated (SM.find symbol first) in
          if SS.mem symbol nullable then loop accumulated rest
          else accumulated, false
  in
  loop SS.empty symbols

let analyze grammar =
  let nullable = ref SS.empty in
  let first = ref (empty_sets grammar.nonterminals) in
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter
      (fun p ->
        let terminals, empty = first_sequence grammar !nullable !first p.rhs in
        let old = SM.find p.lhs !first in
        let updated = SS.union old terminals in
        if not (SS.equal old updated) then begin
          first := SM.add p.lhs updated !first;
          changed := true
        end;
        if empty && not (SS.mem p.lhs !nullable) then begin
          nullable := SS.add p.lhs !nullable;
          changed := true
        end)
      grammar.productions
  done;
  let follow = ref (SM.add grammar.start (SS.singleton "$")
                      (empty_sets grammar.nonterminals)) in
  changed := true;
  while !changed do
    changed := false;
    List.iter
      (fun p ->
        let rec visit = function
          | [] -> ()
          | symbol :: suffix ->
              if SS.mem symbol grammar.nonterminals then begin
                let suffix_first, suffix_empty =
                  first_sequence grammar !nullable !first suffix
                in
                let additions =
                  if suffix_empty then
                    SS.union suffix_first (SM.find p.lhs !follow)
                  else suffix_first
                in
                let old = SM.find symbol !follow in
                let updated = SS.union old additions in
                if not (SS.equal old updated) then begin
                  follow := SM.add symbol updated !follow;
                  changed := true
                end
              end;
              visit suffix
        in
        visit p.rhs)
      grammar.productions
  done;
  let table = List.fold_left
    (fun table p ->
      let lookaheads, empty = first_sequence grammar !nullable !first p.rhs in
      let lookaheads =
        if empty then SS.union lookaheads (SM.find p.lhs !follow)
        else lookaheads
      in
      SS.fold
        (fun terminal table ->
          let key = p.lhs, terminal in
          let previous = match TM.find_opt key table with
            | None -> []
            | Some entries -> entries
          in
          TM.add key (p :: previous) table)
        lookaheads table)
    TM.empty grammar.productions
  in
  { nullable = !nullable; first = !first; follow = !follow;
    table = TM.map List.rev table }

let set_text set = "{" ^ String.concat ", " (SS.elements set) ^ "}"

let production_text p =
  Printf.sprintf "#%d %s -> %s" p.id p.lhs
    (match p.rhs with [] -> "eps" | rhs -> String.concat " " rhs)

let conflicts analysis =
  TM.bindings analysis.table
  |> List.filter (fun (_, entries) -> List.length entries > 1)

let report grammar analysis =
  let buffer = Buffer.create 512 in
  let line text = Buffer.add_string buffer (text ^ "\n") in
  line ("START = " ^ grammar.start);
  line ("TERMINALI = " ^ set_text grammar.terminals);
  line ("NONTERMINALI = " ^ set_text grammar.nonterminals);
  line ("NULLABLE = " ^ set_text analysis.nullable);
  SS.iter
    (fun symbol ->
      line (Printf.sprintf "FIRST(%s) = %s; nullable = %b" symbol
              (set_text (SM.find symbol analysis.first))
              (SS.mem symbol analysis.nullable));
      line (Printf.sprintf "FOLLOW(%s) = %s" symbol
              (set_text (SM.find symbol analysis.follow))))
    grammar.nonterminals;
  line "TABELLA (celle non vuote):";
  TM.iter
    (fun (nt, terminal) entries ->
      line (Printf.sprintf "  M[%s, %s] = %s" nt terminal
              (String.concat " ; " (List.map production_text entries))))
    analysis.table;
  let collisions = conflicts analysis in
  if collisions = [] then line "CONFLITTI: nessuno"
  else begin
    line "CONFLITTI:";
    List.iter
      (fun ((nt, terminal), entries) ->
        line (Printf.sprintf "  M[%s, %s]: %s" nt terminal
                (String.concat " ; "
                   (List.map
                      (fun p -> Printf.sprintf "%s (riga %d)"
                          (production_text p) p.line)
                      entries))))
      collisions;
    line "Riconoscimento non avviato."
  end;
  Buffer.contents buffer

let recognize grammar analysis word_text =
  let input = Array.of_list (words word_text) in
  let length = Array.length input in
  let trace = Buffer.create 256 in
  Buffer.add_string trace "TRACCIA:\n";
  let expected_for symbol =
    if SS.mem symbol grammar.nonterminals then
      TM.fold
        (fun (nt, terminal) _ set ->
          if nt = symbol then SS.add terminal set else set)
        analysis.table SS.empty
    else SS.singleton symbol
  in
  let reject index expected reason =
    let found = if index < length then Printf.sprintf "%S" input.(index)
      else "$ (fine input)" in
    Error (Buffer.contents trace ^
           Printf.sprintf
             "RIFIUTATA: indice token %d; trovato %s; attesi %s; %s\n"
             index found (set_text expected) reason)
  in
  let rec loop index stack =
    match stack with
    | [] ->
        if index = length then
          Ok (Buffer.contents trace ^ "ACCETTATA\n")
        else reject index (SS.singleton "$") "input residuo"
    | symbol :: rest ->
        let expected = expected_for symbol in
        if index < length && not (SS.mem input.(index) grammar.terminals) then
          reject index expected
            (if input.(index) = "$" then "il marcatore $ è riservato"
             else "terminale non dichiarato")
        else
          let lookahead = if index = length then "$" else input.(index) in
          if symbol = "$" then
            if index = length then loop index rest
            else reject index expected "attesa la fine dell'input"
          else if SS.mem symbol grammar.terminals then
            if symbol = lookahead then loop (index + 1) rest
            else reject index expected "terminale diverso da quello atteso"
          else
            match TM.find_opt (symbol, lookahead) analysis.table with
            | None -> reject index expected ("cella vuota per " ^ symbol)
            | Some [p] ->
                Buffer.add_string trace
                  (Printf.sprintf "  indice %d: %s\n" index (production_text p));
                loop index (p.rhs @ rest)
            | Some _ ->
                reject index expected "errore interno: tabella non deterministica"
  in
  loop 0 [grammar.start; "$"]

let run ~grammar_text ~word_text =
  try
    let grammar = parse grammar_text in
    let analysis = analyze grammar in
    let prefix = report grammar analysis in
    if conflicts analysis <> [] then Ok prefix
    else
      match recognize grammar analysis word_text with
      | Ok result -> Ok (prefix ^ result)
      | Error result -> Error (prefix ^ result)
  with
  | Grammar_error (line, message) ->
      Error (Printf.sprintf "Errore grammatica, riga %d: %s\n" line message)
