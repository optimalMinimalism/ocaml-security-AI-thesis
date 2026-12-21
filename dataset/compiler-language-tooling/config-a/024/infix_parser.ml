type span = { start_offset : int; end_offset : int }

type associativity = Left | Right | Nonassoc

type operator = {
  symbol : string;
  precedence : int;
  associativity : associativity;
}

type expr = { node : node; span : span }
and node =
  | Integer of string
  | Identifier of string
  | Binary of string * expr * expr

type error_kind = Configuration | Lexical | Syntax

type error = {
  kind : error_kind;
  span : span option;
  message : string;
}

exception Parse_failure of error

let fail ?span kind message =
  raise (Parse_failure { kind; span; message })

let is_symbol_char = function
  | '+' | '-' | '*' | '/' | '%' | '=' | '<' | '>' | '!'
  | '&' | '|' | '^' | '~' | '?' -> true
  | _ -> false

let validate operators =
  let symbols = Hashtbl.create 16 in
  let precedences = Hashtbl.create 16 in
  List.iter
    (fun op ->
      if op.symbol = "" || not (String.for_all is_symbol_char op.symbol) then
        fail Configuration
          (Printf.sprintf "Simbolo di operatore non valido: %S" op.symbol);
      if op.precedence < 0 then
        fail Configuration
          (Printf.sprintf "Precedenza negativa per %S" op.symbol);
      if Hashtbl.mem symbols op.symbol then
        fail Configuration
          (Printf.sprintf "Simbolo duplicato: %S" op.symbol);
      Hashtbl.add symbols op.symbol ();
      match Hashtbl.find_opt precedences op.precedence with
      | Some assoc when assoc <> op.associativity ->
          fail Configuration
            (Printf.sprintf
               "Associativita incompatibili alla precedenza %d"
               op.precedence)
      | Some _ -> ()
      | None -> Hashtbl.add precedences op.precedence op.associativity)
    operators

 type token_kind =
  | TInt of string
  | TIdent of string
  | TOp of operator
  | TLparen
  | TRparen
  | TEnd

 type token = { kind : token_kind; location : span }

let is_digit c = c >= '0' && c <= '9'

let is_ident_start = function
  | 'a' .. 'z' | 'A' .. 'Z' | '_' -> true
  | _ -> false

let is_ident_continue c = is_ident_start c || is_digit c

let lex operators text =
  let length = String.length text in
  let sorted =
    List.sort
      (fun a b -> compare (String.length b.symbol) (String.length a.symbol))
      operators
  in
  let matches offset symbol =
    let n = String.length symbol in
    if n > length - offset then false
    else
      let rec check j =
        j = n || (text.[offset + j] = symbol.[j] && check (j + 1))
      in
      check 0
  in
  let rec scan_while predicate i =
    if i < length && predicate text.[i] then scan_while predicate (i + 1)
    else i
  in
  let token kind start_offset end_offset =
    { kind; location = { start_offset; end_offset } }
  in
  let rec scan i acc =
    if i = length then
      Array.of_list (List.rev (token TEnd i i :: acc))
    else
      match text.[i] with
      | ' ' | '\t' | '\r' | '\n' -> scan (i + 1) acc
      | '(' -> scan (i + 1) (token TLparen i (i + 1) :: acc)
      | ')' -> scan (i + 1) (token TRparen i (i + 1) :: acc)
      | c when is_digit c ->
          let j = scan_while is_digit (i + 1) in
          scan j (token (TInt (String.sub text i (j - i))) i j :: acc)
      | c when is_ident_start c ->
          let j = scan_while is_ident_continue (i + 1) in
          scan j (token (TIdent (String.sub text i (j - i))) i j :: acc)
      | c ->
          match List.find_opt (fun op -> matches i op.symbol) sorted with
          | Some op ->
              let j = i + String.length op.symbol in
              scan j (token (TOp op) i j :: acc)
          | None ->
              fail Lexical ~span:{ start_offset = i; end_offset = i + 1 }
                (Printf.sprintf "Carattere non riconosciuto: %C" c)
  in
  scan 0 []

let parse operators text =
  try
    validate operators;
    let tokens = lex operators text in
    let cursor = ref 0 in
    let peek () = tokens.(!cursor) in
    let advance () = incr cursor in
    let syntax token message = fail Syntax ~span:token.location message in
    (* Il limite include una precedenza e indica se ammetterne l'uguaglianza.
       Non si somma 1: anche max_int e' una precedenza valida. *)
    let admitted minimum precedence =
      match minimum with
      | None -> true
      | Some (bound, inclusive) ->
          precedence > bound || (inclusive && precedence = bound)
    in
    let rec expression minimum =
      let lhs = atom () in
      continue minimum None lhs
    and continue minimum previous_precedence lhs =
      let token = peek () in
      match token.kind with
      | TOp op when admitted minimum op.precedence ->
          if op.associativity = Nonassoc
             && previous_precedence = Some op.precedence then
            syntax token
              (Printf.sprintf
                 "Catena non associativa alla precedenza %d: usare parentesi"
                 op.precedence);
          advance ();
          let inclusive = op.associativity = Right in
          let rhs = expression (Some (op.precedence, inclusive)) in
          let combined = {
            node = Binary (op.symbol, lhs, rhs);
            span = {
              start_offset = lhs.span.start_offset;
              end_offset = rhs.span.end_offset;
            };
          } in
          continue minimum (Some op.precedence) combined
      | _ -> lhs
    and atom () =
      let token = peek () in
      match token.kind with
      | TInt value ->
          advance ();
          { node = Integer value; span = token.location }
      | TIdent name ->
          advance ();
          { node = Identifier name; span = token.location }
      | TLparen ->
          advance ();
          let enclosed = expression None in
          let closing = peek () in
          (match closing.kind with
           | TRparen ->
               advance ();
               { enclosed with span = {
                   start_offset = token.location.start_offset;
                   end_offset = closing.location.end_offset;
                 } }
           | _ -> syntax closing "Parentesi chiusa ')' attesa")
      | TEnd -> syntax token "Operando mancante a fine input"
      | TRparen -> syntax token "Operando mancante prima di ')'"
      | TOp op ->
          syntax token
            (Printf.sprintf "Operando mancante prima di %S" op.symbol)
    in
    let ast = expression None in
    let trailing = peek () in
    (match trailing.kind with
     | TEnd -> Ok ast
     | TRparen -> syntax trailing "Parentesi chiusa senza apertura"
     | _ -> syntax trailing "Token residuo dopo l'espressione");
  with Parse_failure error -> Error error
