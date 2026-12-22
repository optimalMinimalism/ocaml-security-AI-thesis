type operator = Add | Subtract | Multiply | Divide

type expr =
  | Number of float
  | Cell of string
  | Binary of operator * expr * expr
  | Call of string * expr list

type error = { path : string; message : string }

let ( let* ) = Result.bind
let fail path message = Error { path; message }
let field_path path key = path ^ "." ^ key
let index_path path i = Printf.sprintf "%s[%d]" path i

let finite x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let letter = function
  | 'a' .. 'z' | 'A' .. 'Z' -> true
  | _ -> false

let digit = function '0' .. '9' -> true | _ -> false

let valid_name s = String.length s > 0 && String.for_all letter s

let valid_address s =
  let n = String.length s in
  let rec letters i =
    if i < n && letter s.[i] then letters (i + 1) else i
  in
  let rec digits i =
    i = n || (digit s.[i] && digits (i + 1))
  in
  let i = letters 0 in
  i > 0 && i < n && s.[i] >= '1' && s.[i] <= '9' && digits (i + 1)

let normalize_name path s =
  if valid_name s then Ok (String.uppercase_ascii s)
  else fail path "Il nome deve contenere una o più lettere ASCII"

let normalize_address path s =
  if valid_address s then Ok (String.uppercase_ascii s)
  else fail path "Indirizzo atteso: lettere ASCII e intero positivo senza zeri iniziali"

(* Validate strict JSON syntax and turn integer tokens into floating-point
   tokens before Yojson.Basic parses them. This avoids machine-int overflow
   for JSON integers that are nevertheless representable as finite floats. *)
exception Json_syntax of string

let prepare_json source =
  let n = String.length source in
  let pos = ref 0 in
  let out = Buffer.create n in
  let syntax message =
    raise (Json_syntax (Printf.sprintf "%s (posizione %d)" message !pos))
  in
  let peek () = if !pos < n then Some source.[!pos] else None in
  let emit () =
    Buffer.add_char out source.[!pos];
    incr pos
  in
  let rec whitespace () =
    match peek () with
    | Some (' ' | '\t' | '\r' | '\n') -> emit (); whitespace ()
    | _ -> ()
  in
  let expect c =
    if peek () = Some c then emit ()
    else syntax (Printf.sprintf "Atteso '%c'" c)
  in
  let hex = function
    | '0' .. '9' | 'a' .. 'f' | 'A' .. 'F' -> true
    | _ -> false
  in
  let string_token () =
    expect '"';
    let rec loop () =
      match peek () with
      | None -> syntax "Stringa non terminata"
      | Some '"' -> emit ()
      | Some '\\' ->
          emit ();
          (match peek () with
           | Some ('"' | '\\' | '/' | 'b' | 'f' | 'n' | 'r' | 't') -> emit ()
           | Some 'u' ->
               emit ();
               for _ = 1 to 4 do
                 match peek () with
                 | Some c when hex c -> emit ()
                 | _ -> syntax "Escape Unicode non valido"
               done
           | _ -> syntax "Escape non valido");
          loop ()
      | Some c when Char.code c < 32 -> syntax "Carattere di controllo nella stringa"
      | Some _ -> emit (); loop ()
    in
    loop ()
  in
  let number_token () =
    let start = !pos in
    if peek () = Some '-' then emit ();
    let rec digits () =
      match peek () with
      | Some c when digit c -> emit (); digits ()
      | _ -> ()
    in
    (match peek () with
     | Some '0' -> emit ()
     | Some ('1' .. '9') -> emit (); digits ()
     | _ -> syntax "Numero non valido");
    let floating = ref false in
    if peek () = Some '.' then begin
      floating := true;
      emit ();
      (match peek () with
       | Some c when digit c -> digits ()
       | _ -> syntax "Cifre mancanti dopo il punto")
    end;
    (match peek () with
     | Some ('e' | 'E') ->
         floating := true;
         emit ();
         (match peek () with Some ('+' | '-') -> emit () | _ -> ());
         (match peek () with
          | Some c when digit c -> digits ()
          | _ -> syntax "Esponente non valido")
     | _ -> ());
    if !pos = start then syntax "Numero atteso";
    if not !floating then Buffer.add_string out ".0"
  in
  let literal text =
    String.iter (fun c -> expect c) text
  in
  let rec value () =
    whitespace ();
    match peek () with
    | Some '"' -> string_token ()
    | Some '{' -> object_value ()
    | Some '[' -> array_value ()
    | Some 't' -> literal "true"
    | Some 'f' -> literal "false"
    | Some 'n' -> literal "null"
    | Some ('-' | '0' .. '9') -> number_token ()
    | _ -> syntax "Valore JSON atteso"
  and object_value () =
    expect '{';
    whitespace ();
    if peek () = Some '}' then emit ()
    else begin
      member ();
      object_tail ()
    end
  and member () =
    whitespace ();
    string_token ();
    whitespace ();
    expect ':';
    value ()
  and object_tail () =
    whitespace ();
    match peek () with
    | Some '}' -> emit ()
    | Some ',' -> emit (); member (); object_tail ()
    | _ -> syntax "Attesa ',' oppure '}'"
  and array_value () =
    expect '[';
    whitespace ();
    if peek () = Some ']' then emit ()
    else begin value (); array_tail () end
  and array_tail () =
    whitespace ();
    match peek () with
    | Some ']' -> emit ()
    | Some ',' -> emit (); value (); array_tail ()
    | _ -> syntax "Attesa ',' oppure ']'"
  in
  value ();
  whitespace ();
  if !pos <> n then syntax "Dati dopo il valore JSON";
  Buffer.contents out

let required path fields key =
  match List.assoc_opt key fields with
  | Some value -> Ok value
  | None -> fail (field_path path key) "Campo obbligatorio mancante"

let string_field path fields key =
  let* value = required path fields key in
  match value with
  | `String s -> Ok s
  | _ -> fail (field_path path key) "Stringa attesa"

let operator_of_string path = function
  | "+" -> Ok Add
  | "-" -> Ok Subtract
  | "*" -> Ok Multiply
  | "/" -> Ok Divide
  | _ -> fail path "Operatore ammesso: +, -, * oppure /"

let string_of_operator = function
  | Add -> "+"
  | Subtract -> "-"
  | Multiply -> "*"
  | Divide -> "/"

let rec of_json path = function
  | `Assoc fields ->
      let* kind = string_field path fields "kind" in
      (match kind with
       | "number" ->
           let p = field_path path "value" in
           let* value = required path fields "value" in
           (match value with
            | `Int i -> Ok (Number (float_of_int i))
            | `Float x when finite x -> Ok (Number x)
            | `Float _ -> fail p "Il numero deve essere finito"
            | _ -> fail p "Numero JSON atteso")
       | "cell" ->
           let* address = string_field path fields "address" in
           let* address = normalize_address (field_path path "address") address in
           Ok (Cell address)
       | "binary" ->
           let* op = string_field path fields "op" in
           let* op = operator_of_string (field_path path "op") op in
           let* left_json = required path fields "left" in
           let* left = of_json (field_path path "left") left_json in
           let* right_json = required path fields "right" in
           let* right = of_json (field_path path "right") right_json in
           Ok (Binary (op, left, right))
       | "call" ->
           let* name = string_field path fields "name" in
           let* name = normalize_name (field_path path "name") name in
           let p = field_path path "args" in
           let* args = required path fields "args" in
           (match args with
            | `List values ->
                let rec loop i acc = function
                  | [] -> Ok (Call (name, List.rev acc))
                  | value :: rest ->
                      let* arg = of_json (index_path p i) value in
                      loop (i + 1) (arg :: acc) rest
                in
                loop 0 [] values
            | _ -> fail p "Array atteso")
       | _ -> fail (field_path path "kind") "Tipo di espressione sconosciuto")
  | _ -> fail path "Oggetto JSON atteso"

let rec to_json path = function
  | Number x ->
      if finite x then Ok (`Assoc ["kind", `String "number"; "value", `Float x])
      else fail (field_path path "value") "Il numero deve essere finito"
  | Cell address ->
      let* address = normalize_address (field_path path "address") address in
      Ok (`Assoc ["kind", `String "cell"; "address", `String address])
  | Binary (op, left, right) ->
      let* left = to_json (field_path path "left") left in
      let* right = to_json (field_path path "right") right in
      Ok (`Assoc ["kind", `String "binary";
                  "op", `String (string_of_operator op);
                  "left", left; "right", right])
  | Call (name, args) ->
      let* name = normalize_name (field_path path "name") name in
      let p = field_path path "args" in
      let rec loop i acc = function
        | [] -> Ok (List.rev acc)
        | arg :: rest ->
            let* json = to_json (index_path p i) arg in
            loop (i + 1) (json :: acc) rest
      in
      let* args = loop 0 [] args in
      Ok (`Assoc ["kind", `String "call"; "name", `String name;
                  "args", `List args])

let decode source =
  let parsed =
    try Ok (Yojson.Basic.from_string (prepare_json source)) with
    | Json_syntax message -> fail "$" message
    | Yojson.Json_error message -> fail "$" message
    | Failure message -> fail "$" message
  in
  let* json = parsed in
  of_json "$" json

let encode expr =
  let* json = to_json "$" expr in
  Ok (Yojson.Basic.to_string json)
