module S = Set.Make (String)
module M = Map.Make (String)

exception Error of string

type production = { id : int; lhs : string; rhs : string list }

let fail_line n msg = raise (Error (Printf.sprintf "Riga %d: %s" n msg))

let words s =
  String.split_on_char ' ' (String.map (function '\t' | '\r' | '\n' -> ' ' | c -> c) s)
  |> List.filter (fun x -> x <> "")

let identifier s =
  let first = function 'a'..'z' | 'A'..'Z' | '_' -> true | _ -> false in
  let rest = function 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' | '\'' -> true | _ -> false in
  String.length s > 0 && first s.[0] &&
  let rec loop i = i = String.length s || (rest s.[i] && loop (i + 1)) in
  loop 1 && s <> "eps"

let parse text =
  let start = ref None and tokens = ref None and productions = ref [] and next = ref 1 in
  let check n x = if not (identifier x) then fail_line n ("identificatore non valido: " ^ x) in
  let lines = String.split_on_char '\n' text in
  List.iteri (fun i line ->
    let n = i + 1 in
    match words line with
    | [] -> ()
    | "start" :: xs ->
        (match xs, !start with
         | [x], None -> check n x; start := Some (x, n)
         | _, Some _ -> fail_line n "dichiarazione start duplicata"
         | _ -> fail_line n "atteso: start SIMBOLO")
    | "tokens" :: xs ->
        (match !tokens with
         | Some _ -> fail_line n "dichiarazione tokens duplicata"
         | None ->
             let set = List.fold_left (fun acc x ->
               check n x;
               if S.mem x acc then fail_line n ("terminale duplicato: " ^ x);
               S.add x acc) S.empty xs in
             tokens := Some (set, n))
    | lhs :: "->" :: tail ->
        check n lhs;
        let add alt =
          let rhs = match List.rev alt with
            | [] -> fail_line n "alternativa vuota: usare eps"
            | ["eps"] -> []
            | xs -> List.iter (check n) xs; xs
          in
          productions := ({ id = !next; lhs; rhs }, n) :: !productions;
          incr next
        in
        let rec alternatives acc = function
          | [] -> add acc
          | "|" :: rest -> add acc; alternatives [] rest
          | x :: rest -> alternatives (x :: acc) rest
        in
        alternatives [] tail
    | _ -> fail_line n "dichiarazione o produzione non valida"
  ) lines;
  let start, start_line = match !start with Some x -> x | None -> fail_line 1 "manca start" in
  let terminals, token_line = match !tokens with Some x -> x | None -> fail_line 1 "manca tokens" in
  let ps = List.rev !productions in
  let nts = List.fold_left (fun s (p, _) -> S.add p.lhs s) S.empty ps in
  if not (S.mem start nts) then fail_line start_line ("simbolo iniziale senza produzioni: " ^ start);
  let overlap = S.inter nts terminals in
  if not (S.is_empty overlap) then fail_line token_line ("terminale anche non terminale: " ^ S.min_elt overlap);
  List.iter (fun (p, n) -> List.iter (fun x ->
    if not (S.mem x nts || S.mem x terminals) then fail_line n ("simbolo non dichiarato: " ^ x)
  ) p.rhs) ps;
  (start, terminals, nts, List.map fst ps)

let set_find key map = match M.find_opt key map with Some x -> x | None -> S.empty
let add_to key values map = M.add key (S.union values (set_find key map)) map

let fixed f initial =
  let rec loop x = let y = f x in if y = x then x else loop y in loop initial

let sequence_first nts nullable first seq =
  let rec loop acc = function
    | [] -> (acc, true)
    | x :: xs when S.mem x nts ->
        let acc = S.union acc (set_find x first) in
        if S.mem x nullable then loop acc xs else (acc, false)
    | x :: _ -> (S.add x acc, false)
  in loop S.empty seq

let show_set s = "{" ^ String.concat ", " (S.elements s) ^ "}"
let show_production p = Printf.sprintf "%d: %s -> %s" p.id p.lhs
  (if p.rhs = [] then "eps" else String.concat " " p.rhs)

let run ~grammar_text ~word_text =
  try
    let start, terminals, nts, ps = parse grammar_text in
    let nullable = fixed (fun current ->
      List.fold_left (fun acc p ->
        if List.for_all (fun x -> S.mem x current) p.rhs then S.add p.lhs acc else acc
      ) current ps) S.empty in
    let first = fixed (fun current ->
      List.fold_left (fun acc p ->
        let f, _ = sequence_first nts nullable current p.rhs in add_to p.lhs f acc
      ) current ps) M.empty in
    let follow = fixed (fun current ->
      List.fold_left (fun acc p ->
        let rec visit acc = function
          | [] -> acc
          | x :: rest ->
              let acc = if S.mem x nts then
                let f, empty = sequence_first nts nullable first rest in
                let f = if empty then S.union f (set_find p.lhs current) else f in
                add_to x f acc
              else acc in
              visit acc rest
        in visit acc p.rhs
      ) current ps) (M.singleton start (S.singleton "$")) in
    let table = List.fold_left (fun table p ->
      let f, empty = sequence_first nts nullable first p.rhs in
      let lookaheads = if empty then S.union f (set_find p.lhs follow) else f in
      S.fold (fun token table ->
        let row = match M.find_opt p.lhs table with Some r -> r | None -> M.empty in
        let cell = match M.find_opt token row with Some c -> c | None -> [] in
        M.add p.lhs (M.add token (p :: cell) row) table
      ) lookaheads table
    ) M.empty ps in
    let lines = ref [] in
    let emit s = lines := s :: !lines in
    S.iter (fun nt -> emit (Printf.sprintf "%s: NULLABLE=%b FIRST=%s FOLLOW=%s" nt
      (S.mem nt nullable) (show_set (set_find nt first)) (show_set (set_find nt follow)))) nts;
    emit "Tabella:";
    let conflicts = ref [] in
    M.iter (fun nt row -> M.iter (fun token cell ->
      let cell = List.rev cell in
      emit (Printf.sprintf "  [%s, %s] = %s" nt token
        (String.concat "; " (List.map show_production cell)));
      if List.length cell > 1 then conflicts := (nt, token, cell) :: !conflicts
    ) row) table;
    if !conflicts <> [] then begin
      emit "Conflitti:";
      List.iter (fun (nt, token, cell) -> emit (Printf.sprintf "  [%s, %s]: %s" nt token
        (String.concat "; " (List.map show_production cell)))) (List.rev !conflicts)
    end else begin
      let input = Array.of_list (words word_text @ ["$"]) in
      let index = ref 0 and stack = ref [start; "$"] and trace = ref [] and outcome = ref None in
      let reject expected =
        outcome := Some (Printf.sprintf "Rifiutata all'indice %d: trovato %s; attesi %s"
          !index input.(!index) (show_set expected))
      in
      while !outcome = None do
        match !stack with
        | [] -> outcome := Some "Rifiutata: pila vuota inattesa"
        | top :: rest ->
            let look = input.(!index) in
            if top = "$" && look = "$" && !index = Array.length input - 1 then
              outcome := Some "Accettata"
            else if S.mem top nts then begin
              let row = match M.find_opt top table with Some r -> r | None -> M.empty in
              match M.find_opt look row with
              | Some [p] -> trace := p :: !trace; stack := p.rhs @ rest
              | _ -> reject (M.fold (fun token _ acc -> S.add token acc) row S.empty)
            end else if top = look && (top <> "$" || !index = Array.length input - 1) then begin
              stack := rest; incr index
            end else reject (S.singleton top)
      done;
      emit "Traccia:";
      List.iter (fun p -> emit ("  " ^ show_production p)) (List.rev !trace);
      emit (Option.get !outcome)
    end;
    Ok (String.concat "\n" (List.rev !lines))
  with Error message -> Error message
