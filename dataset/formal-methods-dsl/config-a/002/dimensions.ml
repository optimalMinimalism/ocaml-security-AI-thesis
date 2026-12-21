type dimension = { length : int; mass : int; time : int }

type checked_expression = {
  dimension : dimension;
  canonical : string;
}

type error_kind =
  | Syntax_error of string
  | Unknown_variable of string
  | Duplicate_variable of string
  | Incompatible_dimensions of dimension * dimension

type error = {
  offset : int;
  kind : error_kind;
}

exception Invalid_program of error

let fail offset kind = raise (Invalid_program { offset; kind })
let syntax offset message = fail offset (Syntax_error message)

let dimensionless = { length = 0; mass = 0; time = 0 }

let add a b =
  { length = a.length + b.length;
    mass = a.mass + b.mass;
    time = a.time + b.time }

let subtract a b =
  { length = a.length - b.length;
    mass = a.mass - b.mass;
    time = a.time - b.time }

let scale a n =
  { length = a.length * n;
    mass = a.mass * n;
    time = a.time * n }

let canonical d =
  Printf.sprintf "L^%d M^%d T^%d" d.length d.mass d.time

let is_digit = function '0' .. '9' -> true | _ -> false
let is_lower = function 'a' .. 'z' -> true | _ -> false
let is_name_char c = is_lower c || is_digit c || c = '_'
let is_space = function
  | ' ' | '\t' | '\r' | '\n' | '\012' | '\011' -> true
  | _ -> false

let check source =
  let size = String.length source in
  let position = ref 0 in
  let variables = Hashtbl.create 16 in
  let skip_spaces () =
    while !position < size && is_space source.[!position] do
      incr position
    done
  in
  let peek () =
    skip_spaces ();
    if !position = size then None else Some source.[!position]
  in
  let expect character =
    match peek () with
    | Some c when c = character -> incr position
    | _ -> syntax !position (Printf.sprintf "Atteso '%c'" character)
  in
  let read_name () =
    skip_spaces ();
    let start = !position in
    if start = size || not (is_lower source.[start]) then
      syntax start "Atteso un nome";
    incr position;
    while !position < size && is_name_char source.[!position] do
      incr position
    done;
    (start, String.sub source start (!position - start))
  in
  let read_variable_name () =
    let start, name = read_name () in
    if name = "var" || name = "check" then
      syntax start "Una parola riservata non può essere un nome";
    (start, name)
  in
  let consume_digits () =
    let start = !position in
    while !position < size && is_digit source.[!position] do
      incr position
    done;
    if !position = start then syntax start "Attese cifre decimali";
    String.sub source start (!position - start)
  in
  let read_integer () =
    skip_spaces ();
    let start = !position in
    let sign =
      match peek () with
      | Some '-' -> incr position; "-"
      | Some '+' -> incr position; "+"
      | _ -> ""
    in
    skip_spaces ();
    let digits = consume_digits () in
    match int_of_string_opt (sign ^ digits) with
    | Some n -> n
    | None -> syntax start "Intero fuori dall'intervallo del tipo int"
  in
  let rec expression () =
    match peek () with
    | None -> syntax !position "Attesa un'espressione"
    | Some c when is_digit c ->
        (* I numeri non vengono valutati: anche letterali molto grandi
           hanno dimensione nulla. *)
        ignore (consume_digits ());
        dimensionless
    | Some c when is_lower c ->
        let start, name = read_variable_name () in
        (match Hashtbl.find_opt variables name with
         | Some d -> d
         | None -> fail start (Unknown_variable name))
    | Some '(' ->
        incr position;
        let left = expression () in
        let operator = peek () in
        let operator_offset = !position in
        let result =
          match operator with
          | Some '+' ->
              incr position;
              let right = expression () in
              if left <> right then
                fail operator_offset (Incompatible_dimensions (left, right));
              left
          | Some '*' ->
              incr position;
              let right = expression () in
              add left right
          | Some '/' ->
              incr position;
              let right = expression () in
              subtract left right
          | Some '^' ->
              incr position;
              let exponent = read_integer () in
              scale left exponent
          | _ -> syntax operator_offset "Atteso uno degli operatori +, *, /, ^"
        in
        expect ')';
        result
    | Some _ -> syntax !position "Attesa un'espressione"
  in
  let declaration () =
    let start, name = read_variable_name () in
    if Hashtbl.mem variables name then
      fail start (Duplicate_variable name);
    expect ':';
    expect '[';
    let length = read_integer () in
    expect ',';
    let mass = read_integer () in
    expect ',';
    let time = read_integer () in
    expect ']';
    expect ';';
    Hashtbl.add variables name { length; mass; time }
  in
  let rec program checks_started results =
    match peek () with
    | None ->
        if not checks_started then syntax !position "Atteso almeno un controllo check";
        List.rev results
    | Some _ ->
        let start, keyword = read_name () in
        match keyword with
        | "var" when not checks_started ->
            declaration ();
            program false results
        | "check" ->
            let dimension = expression () in
            expect ';';
            let checked = { dimension; canonical = canonical dimension } in
            program true (checked :: results)
        | "var" ->
            syntax start "Le dichiarazioni devono precedere tutti i controlli"
        | _ -> syntax start "Atteso var oppure check"
  in
  try Ok (program false []) with
  | Invalid_program error -> Error error
