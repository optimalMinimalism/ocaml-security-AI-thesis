type associativity = Left | Right | Nonassoc

type operator = {
  symbol : string;
  precedence : int;
  associativity : associativity;
}

type span = { start : int; stop : int }

type ast = { node : node; span : span }
and node =
  | Integer of string
  | Identifier of string
  | Binary of { operator : string; left : ast; right : ast }

type error = {
  span : span option;
  description : string;
}

exception Failure of error

let fail span description = raise (Failure { span; description })
let syntax (location : span) description = fail (Some location) description

let is_operator_char = function
  | '+' | '-' | '*' | '/' | '%' | '=' | '<' | '>' | '!'
  | '&' | '|' | '^' | '~' | '?' -> true
  | _ -> false

let validate (operators : operator list) =
  let symbols = Hashtbl.create 16 in
  let precedences = Hashtbl.create 16 in
  List.iter
    (fun (op : operator) ->
      if op.symbol = "" || not (String.for_all is_operator_char op.symbol) then
        fail None (Printf.sprintf "Simbolo di operatore non valido: %S" op.symbol);
      if op.precedence < 0 then
        fail None (Printf.sprintf "Precedenza negativa per %S" op.symbol);
      if Hashtbl.mem symbols op.symbol then
        fail None (Printf.sprintf "Simbolo duplicato: %S" op.symbol);
      Hashtbl.add symbols op.symbol ();
      match Hashtbl.find_opt precedences op.precedence with
      | Some assoc when assoc <> op.associativity ->
          fail None
            (Printf.sprintf "Associatività incompatibili alla precedenza %d"
               op.precedence)
      | Some _ -> ()
      | None -> Hashtbl.add precedences op.precedence op.associativity)
    operators;
  List.sort
    (fun (a : operator) (b : operator) ->
      Int.compare (String.length b.symbol) (String.length a.symbol))
    operators

type token_kind =
  | TInt of string
  | TIdentifier of string
  | TOperator of operator
  | TLparen
  | TRparen
  | TEnd

type token = { kind : token_kind; location : span }

let is_digit c = c >= '0' && c <= '9'
let is_initial = function
  | 'A' .. 'Z' | 'a' .. 'z' | '_' -> true
  | _ -> false
let is_continuation c = is_initial c || is_digit c
let is_space = function ' ' | '\t' | '\r' | '\n' -> true | _ -> false

let tokenize (operators : operator list) text =
  let length = String.length text in
  let matches offset symbol =
    let n = String.length symbol in
    if n > length - offset then false
    else
      let rec loop j =
        j = n || (text.[offset + j] = symbol.[j] && loop (j + 1))
      in
      loop 0
  in
  let scan_while predicate offset =
    let position = ref offset in
    while !position < length && predicate text.[!position] do
      incr position
    done;
    !position
  in
  let rec loop offset acc =
    if offset = length then
      Array.of_list
        (List.rev ({ kind = TEnd; location = { start = length; stop = length } } :: acc))
    else if is_space text.[offset] then loop (offset + 1) acc
    else
      let emit kind stop =
        loop stop ({ kind; location = { start = offset; stop } } :: acc)
      in
      match text.[offset] with
      | '(' -> emit TLparen (offset + 1)
      | ')' -> emit TRparen (offset + 1)
      | c when is_digit c ->
          let stop = scan_while is_digit offset in
          emit (TInt (String.sub text offset (stop - offset))) stop
      | c when is_initial c ->
          let stop = scan_while is_continuation offset in
          emit (TIdentifier (String.sub text offset (stop - offset))) stop
      | c when is_operator_char c ->
          (match List.find_opt (fun (op : operator) -> matches offset op.symbol) operators with
           | Some op -> emit (TOperator op) (offset + String.length op.symbol)
           | None ->
               syntax { start = offset; stop = offset + 1 }
                 (Printf.sprintf "Operatore non dichiarato alla posizione %d" offset))
      | c ->
          syntax { start = offset; stop = offset + 1 }
            (Printf.sprintf "Carattere non riconosciuto: %C" c)
  in
  loop 0 []

let token_description = function
  | TInt s -> Printf.sprintf "intero %S" s
  | TIdentifier s -> Printf.sprintf "identificatore %S" s
  | TOperator op -> Printf.sprintf "operatore %S" op.symbol
  | TLparen -> "parentesi '('"
  | TRparen -> "parentesi ')'"
  | TEnd -> "fine dell'input"

let parse operators text =
  try
    let operators = validate operators in
    let tokens = tokenize operators text in
    let position = ref 0 in
    let peek () = tokens.(!position) in
    let advance () = incr position in
    (* Un limite stretto evita [precedence + 1], che potrebbe traboccare
       quando la precedenza è [max_int]. *)
    let admitted minimum strict precedence =
      precedence > minimum || (not strict && precedence = minimum)
    in
    let rec expression minimum strict =
      let left = primary () in
      continue minimum strict left
    and primary () =
      let token = peek () in
      match token.kind with
      | TInt value ->
          advance ();
          { node = Integer value; span = token.location }
      | TIdentifier name ->
          advance ();
          { node = Identifier name; span = token.location }
      | TLparen ->
          advance ();
          let inner = expression 0 false in
          let closing = peek () in
          (match closing.kind with
           | TRparen ->
               advance ();
               { inner with
                 span = { start = token.location.start; stop = closing.location.stop } }
           | _ ->
               syntax closing.location
                 (Printf.sprintf "Attesa ')' per la parentesi aperta all'offset %d; trovato %s"
                    token.location.start (token_description closing.kind)))
      | _ ->
          syntax token.location
            ("Operando mancante: atteso intero, identificatore o '('; trovato "
             ^ token_description token.kind)
    and continue minimum strict left =
      let token = peek () in
      match token.kind with
      | TOperator op when admitted minimum strict op.precedence ->
          advance ();
          let right =
            expression op.precedence (op.associativity <> Right)
          in
          let combined = {
            node = Binary { operator = op.symbol; left; right };
            span = { start = left.span.start; stop = right.span.stop };
          } in
          (match op.associativity, (peek ()).kind with
           | Nonassoc, TOperator next when next.precedence = op.precedence ->
               syntax (peek ()).location
                 (Printf.sprintf
                    "Catena non associativa alla precedenza %d: usare parentesi esplicite"
                    op.precedence)
           | _ -> continue minimum strict combined)
      | _ -> left
    in
    let tree = expression 0 false in
    let remaining = peek () in
    (match remaining.kind with
     | TEnd -> Ok tree
     | TRparen -> syntax remaining.location "Parentesi ')' senza apertura"
     | _ ->
         syntax remaining.location
           ("Token residuo dopo l'espressione: " ^ token_description remaining.kind))
  with Failure error -> Error error
