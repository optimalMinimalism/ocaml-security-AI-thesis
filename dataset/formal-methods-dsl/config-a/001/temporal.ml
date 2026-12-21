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

exception Parse_failure of int * string

let parse source =
  let length = String.length source in
  let position = ref 0 in
  let is_space = function
    | ' ' | '\t' | '\n' | '\r' | '\012' | '\011' -> true
    | _ -> false
  in
  let is_lower = function 'a' .. 'z' -> true | _ -> false in
  let is_identifier_char = function
    | 'a' .. 'z' | '0' .. '9' | '_' -> true
    | _ -> false
  in
  let skip_spaces () =
    while !position < length && is_space source.[!position] do
      incr position
    done
  in
  let fail message = raise (Parse_failure (!position, message)) in
  let expect character =
    skip_spaces ();
    if !position < length && source.[!position] = character then
      incr position
    else
      fail (Printf.sprintf "Carattere atteso: %C" character)
  in
  let rec expression () =
    skip_spaces ();
    if !position = length then fail "Formula attesa";
    match source.[!position] with
    | '(' ->
        incr position;
        parenthesized ()
    | character when is_lower character ->
        let start = !position in
        while !position < length
              && is_identifier_char source.[!position] do
          incr position
        done;
        let name = String.sub source start (!position - start) in
        (match name with
         | "true" -> True
         | "false" -> False
         | _ -> Atom name)
    | _ -> fail "Formula attesa"
  and parenthesized () =
    skip_spaces ();
    if !position = length then fail "Formula o operatore atteso";
    match source.[!position] with
    | ('!' | 'X' | 'F' | 'G') as operator ->
        incr position;
        let operand = expression () in
        expect ')';
        (match operator with
         | '!' -> Not operand
         | 'X' -> Next operand
         | 'F' -> Eventually operand
         | _ -> Always operand)
    | _ ->
        let left = expression () in
        expect '&';
        let right = expression () in
        expect ')';
        And (left, right)
  in
  try
    let formula = expression () in
    skip_spaces ();
    if !position <> length then fail "Contenuto dopo la formula";
    Ok formula
  with
  | Parse_failure (offset, message) ->
      Error (Syntax_error { offset; message })

module Atoms = Set.Make (String)

let evaluate formula trace =
  match trace with
  | [] -> Error Empty_trace
  | _ ->
      let positions =
        Array.of_list (List.map Atoms.of_list trace)
      in
      let length = Array.length positions in
      let rec eval = function
        | True -> Array.make length true
        | False -> Array.make length false
        | Atom name -> Array.map (Atoms.mem name) positions
        | Not operand ->
            let values = eval operand in
            for i = 0 to length - 1 do
              values.(i) <- not values.(i)
            done;
            values
        | And (left, right) ->
            let left_values = eval left in
            let right_values = eval right in
            for i = 0 to length - 1 do
              left_values.(i) <- left_values.(i) && right_values.(i)
            done;
            left_values
        | Next operand ->
            let values = eval operand in
            Array.init length (fun i ->
              if i + 1 < length then values.(i + 1) else false)
        | Eventually operand ->
            let values = eval operand in
            for i = length - 2 downto 0 do
              values.(i) <- values.(i) || values.(i + 1)
            done;
            values
        | Always operand ->
            let values = eval operand in
            for i = length - 2 downto 0 do
              values.(i) <- values.(i) && values.(i + 1)
            done;
            values
      in
      let values = eval formula in
      Ok { values; initial = values.(0) }
