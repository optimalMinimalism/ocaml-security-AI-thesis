type formula =
  | True
  | False
  | Atom of string
  | Not of formula
  | And of formula * formula
  | Next of formula
  | Eventually of formula
  | Always of formula

type error =
  | Syntax_error of { offset : int; message : string }
  | Empty_trace

type evaluation = {
  values : bool array;
  initial : bool;
}

exception Parse_error of int * string

let parse input =
  let length = String.length input in
  let pos = ref 0 in
  let is_space = function
    | ' ' | '\t' | '\n' | '\r' | '\012' | '\011' -> true
    | _ -> false
  in
  let skip () =
    while !pos < length && is_space input.[!pos] do
      incr pos
    done
  in
  let fail message = raise (Parse_error (!pos, message)) in
  let expect c =
    skip ();
    if !pos >= length || input.[!pos] <> c then
      fail (Printf.sprintf "expected '%c'" c);
    incr pos
  in
  let rec formula () =
    skip ();
    if !pos >= length then fail "expected formula";
    match input.[!pos] with
    | 'a' .. 'z' ->
        let start = !pos in
        incr pos;
        while !pos < length &&
          (match input.[!pos] with
           | 'a' .. 'z' | '0' .. '9' | '_' -> true
           | _ -> false)
        do
          incr pos
        done;
        let name = String.sub input start (!pos - start) in
        (match name with
         | "true" -> True
         | "false" -> False
         | _ -> Atom name)
    | '(' ->
        incr pos;
        skip ();
        if !pos >= length then fail "expected formula or operator";
        (match input.[!pos] with
         | '!' | 'X' | 'F' | 'G' as op ->
             incr pos;
             let operand = formula () in
             expect ')';
             (match op with
              | '!' -> Not operand
              | 'X' -> Next operand
              | 'F' -> Eventually operand
              | _ -> Always operand)
         | _ ->
             let left = formula () in
             expect '&';
             let right = formula () in
             expect ')';
             And (left, right))
    | _ -> fail "expected formula"
  in
  try
    let result = formula () in
    skip ();
    if !pos <> length then fail "unexpected trailing input";
    Ok result
  with Parse_error (offset, message) -> Error (Syntax_error { offset; message })

let evaluate formula trace =
  match trace with
  | [] -> Error Empty_trace
  | _ ->
      let positions = Array.of_list trace in
      let n = Array.length positions in
      let rec eval = function
        | True -> Array.make n true
        | False -> Array.make n false
        | Atom name -> Array.map (List.mem name) positions
        | Not f -> Array.map not (eval f)
        | And (left, right) ->
            let a = eval left and b = eval right in
            Array.init n (fun i -> a.(i) && b.(i))
        | Next f ->
            let a = eval f in
            Array.init n (fun i -> i + 1 < n && a.(i + 1))
        | Eventually f ->
            let a = eval f in
            for i = n - 2 downto 0 do
              a.(i) <- a.(i) || a.(i + 1)
            done;
            a
        | Always f ->
            let a = eval f in
            for i = n - 2 downto 0 do
              a.(i) <- a.(i) && a.(i + 1)
            done;
            a
      in
      let values = eval formula in
      Ok { values; initial = values.(0) }
