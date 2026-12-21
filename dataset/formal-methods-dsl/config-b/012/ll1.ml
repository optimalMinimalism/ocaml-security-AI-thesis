module S = Set.Make (String)
module M = Map.Make (String)
module Cell = Map.Make (struct
  type t = string * string
  let compare = compare
end)

type production = { id : int; lhs : string; rhs : string list }
type grammar = { start : string; terminals : S.t; nonterminals : S.t; productions : production list }
exception Grammar_error of int * string

let fail line message = raise (Grammar_error (line, message))
let words s =
  String.split_on_char ' ' (String.map (function '\t' | '\r' | '\n' -> ' ' | c -> c) s)
  |> List.filter (fun x -> x <> "")

let identifier s =
  let first = function 'a'..'z' | 'A'..'Z' | '_' -> true | _ -> false in
  let rest = function 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' -> true | _ -> false in
  String.length s > 0 && first s.[0] &&
  let rec check i = i = String.length s || (rest s.[i] && check (i + 1)) in
  check 1

let valid_symbol line s =
  if not (identifier s) || s = "eps" then fail line ("simbolo non valido o riservato: " ^ s)

let parse text =
  let start = ref None and tokens = ref None and raw = ref [] and next = ref 0 in
  String.split_on_char '\n' text |> List.iteri (fun i line ->
    let n = i + 1 in
    match words line with
    | [] -> ()
    | "start" :: xs ->
        (match xs, !start with
         | [s], None -> valid_symbol n s; start := Some (s, n)
         | _, Some _ -> fail n "dichiarazione start duplicata"
         | _ -> fail n "la dichiarazione start richiede un simbolo")
    | "tokens" :: xs ->
        (match !tokens with
         | Some _ -> fail n "dichiarazione tokens duplicata"
         | None ->
             let set = List.fold_left (fun set s ->
               valid_symbol n s;
               if S.mem s set then fail n ("terminale duplicato: " ^ s);
               S.add s set) S.empty xs in
             tokens := Some (set, n))
    | lhs :: "->" :: tail ->
        valid_symbol n lhs;
        let rec alternatives current acc = function
          | [] -> List.rev (List.rev current :: acc)
          | "|" :: rest -> alternatives [] (List.rev current :: acc) rest
          | x :: rest -> alternatives (x :: current) acc rest
        in
        alternatives [] [] tail |> List.iter (fun alt ->
          let rhs = match alt with
            | [] -> fail n "alternativa vuota: usare eps"
            | ["eps"] -> []
            | xs -> List.iter (valid_symbol n) xs; xs
          in
          incr next; raw := ({ id = !next; lhs; rhs }, n) :: !raw)
    | _ -> fail n "dichiarazione o produzione non valida");
  let start, start_line = match !start with Some x -> x | None -> fail 1 "dichiarazione start mancante" in
  let terminals, token_line = match !tokens with Some x -> x | None -> fail 1 "dichiarazione tokens mancante" in
  let raw = List.rev !raw in
  let nonterminals = List.fold_left (fun set (p, _) -> S.add p.lhs set) S.empty raw in
  S.iter (fun x -> if S.mem x nonterminals then fail token_line ("simbolo terminale e non terminale: " ^ x)) terminals;
  if not (S.mem start nonterminals) then fail start_line ("simbolo iniziale senza produzioni: " ^ start);
  List.iter (fun (p, line) -> List.iter (fun x ->
    if not (S.mem x nonterminals || S.mem x terminals) then fail line ("simbolo non dichiarato: " ^ x)) p.rhs) raw;
  { start; terminals; nonterminals; productions = List.map fst raw }

let get map key = match M.find_opt key map with Some x -> x | None -> S.empty
let add_set key value map = M.add key (S.union value (get map key)) map
let fixed f initial =
  let rec loop x = let y = f x in if x = y then x else loop y in loop initial

let analyze g =
  let nullable = fixed (fun old ->
    List.fold_left (fun acc p ->
      if List.for_all (fun x -> S.mem x old) p.rhs then S.add p.lhs acc else acc)
      old g.productions) S.empty in
  let first_sequence first rhs =
    let rec loop acc = function
      | [] -> acc, true
      | x :: xs when S.mem x g.terminals -> S.add x acc, false
      | x :: xs ->
          let acc = S.union acc (get first x) in
          if S.mem x nullable then loop acc xs else acc, false
    in loop S.empty rhs
  in
  let first = fixed (fun old ->
    List.fold_left (fun acc p ->
      let symbols, _ = first_sequence old p.rhs in add_set p.lhs symbols acc)
      old g.productions) M.empty in
  let follow = fixed (fun old ->
    List.fold_left (fun acc p ->
      let rec visit acc = function
        | [] -> acc
        | x :: xs ->
            let acc = if S.mem x g.nonterminals then
              let symbols, empty = first_sequence first xs in
              let symbols = if empty then S.union symbols (get old p.lhs) else symbols in
              add_set x symbols acc
            else acc in
            visit acc xs
      in visit acc p.rhs) old g.productions)
    (M.singleton g.start (S.singleton "$")) in
  let table = List.fold_left (fun table p ->
    let symbols, empty = first_sequence first p.rhs in
    let symbols = if empty then S.union symbols (get follow p.lhs) else symbols in
    S.fold (fun token table ->
      let key = p.lhs, token in
      let previous = match Cell.find_opt key table with Some xs -> xs | None -> [] in
      Cell.add key (p :: previous) table) symbols table) Cell.empty g.productions
    |> Cell.map List.rev in
  nullable, first, follow, table

let production p =
  Printf.sprintf "%d: %s -> %s" p.id p.lhs
    (match p.rhs with [] -> "eps" | xs -> String.concat " " xs)
let set_text set = "{" ^ String.concat ", " (S.elements set) ^ "}"

let recognize g table word =
  let input = Array.of_list (words word @ ["$"]) in
  let length = Array.length input - 1 in
  let expected nt = Cell.fold (fun (n, token) _ acc -> if n = nt then S.add token acc else acc) table S.empty in
  let rec loop stack index trace =
    match stack with
    | [] -> assert false
    | top :: rest ->
        let actual = input.(index) in
        if top = "$" then
          if index = length then "Riconosciuta\nTraccia:\n" ^
            (if trace = [] then "(nessuna)\n" else String.concat "\n" (List.map production (List.rev trace)) ^ "\n")
          else reject index actual (S.singleton "$") trace
        else if S.mem top g.terminals then
          if index < length && top = actual then loop rest (index + 1) trace
          else reject index actual (S.singleton top) trace
        else
          match Cell.find_opt (top, actual) table with
          | Some [p] when index < length || actual = "$" -> loop (p.rhs @ rest) index (p :: trace)
          | _ -> reject index actual (expected top) trace
  and reject index actual expected trace =
    Printf.sprintf "Rifiutata: indice token %d, trovato %s, attesi %s\nTraccia:\n%s"
      index actual (set_text expected)
      (if trace = [] then "(nessuna)\n" else String.concat "\n" (List.map production (List.rev trace)) ^ "\n")
  in
  (* A literal end marker in the word is not the component's end marker. *)
  let rec invalid i =
    if i = length then None
    else if not (S.mem input.(i) g.terminals) then Some i else invalid (i + 1)
  in
  match invalid 0 with
  | Some i -> Printf.sprintf "Rifiutata: indice token %d, trovato %s, attesi terminali dichiarati %s\nTraccia:\n(nessuna)\n" i input.(i) (set_text g.terminals)
  | None -> loop [g.start; "$"] 0 []

let run ~grammar_text ~word_text =
  try
    let g = parse grammar_text in
    let nullable, first, follow, table = analyze g in
    let b = Buffer.create 512 in
    let add = Buffer.add_string b in
    add ("NULLABLE = " ^ set_text nullable ^ "\nFIRST:\n");
    S.iter (fun n -> add ("  " ^ n ^ " = " ^ set_text (get first n) ^ "\n")) g.nonterminals;
    add "FOLLOW:\n";
    S.iter (fun n -> add ("  " ^ n ^ " = " ^ set_text (get follow n) ^ "\n")) g.nonterminals;
    add "Tabella:\n";
    Cell.iter (fun (n, t) ps ->
      add (Printf.sprintf "  (%s, %s): %s\n" n t (String.concat " ; " (List.map production ps)))) table;
    let conflicts = Cell.bindings table |> List.filter (fun (_, ps) -> List.length ps > 1) in
    (match conflicts with
     | [] -> add "Conflitti: nessuno\n"; add (recognize g table word_text)
     | xs ->
         add "Conflitti:\n";
         List.iter (fun ((n, t), ps) ->
           add (Printf.sprintf "  (%s, %s): %s\n" n t (String.concat " ; " (List.map production ps)))) xs);
    Ok (Buffer.contents b)
  with Grammar_error (line, message) -> Error (Printf.sprintf "Riga %d: %s" line message)
