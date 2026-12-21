type dimension = { length : int; mass : int; time : int }
type checked_expression = { dimension : dimension; canonical : string }
type error = { offset : int; message : string }

exception Error of error

let check source =
  let length = String.length source in
  let pos = ref 0 in
  let variables = Hashtbl.create 16 in
  let fail offset message = raise (Error { offset; message }) in
  let whitespace = function ' ' | '\t' | '\n' | '\r' | '\012' -> true | _ -> false in
  let skip () = while !pos < length && whitespace source.[!pos] do incr pos done in
  let is_letter c = c >= 'a' && c <= 'z' in
  let is_digit c = c >= '0' && c <= '9' in
  let is_name_char c = is_letter c || is_digit c || c = '_' in
  let peek () = skip (); if !pos < length then Some source.[!pos] else None in
  let expect c =
    skip ();
    if !pos < length && source.[!pos] = c then incr pos
    else fail !pos (Printf.sprintf "expected '%c'" c)
  in
  let name () =
    skip ();
    let start = !pos in
    if !pos >= length || not (is_letter source.[!pos]) then fail !pos "expected name";
    incr pos;
    while !pos < length && is_name_char source.[!pos] do incr pos done;
    let value = String.sub source start (!pos - start) in
    if value = "var" || value = "check" then fail start "reserved word cannot be a name";
    (start, value)
  in
  let keyword word =
    skip ();
    let n = String.length word in
    if !pos + n <= length && String.sub source !pos n = word
       && (!pos + n = length || not (is_name_char source.[!pos + n]))
    then (pos := !pos + n; true) else false
  in
  let integer ~signed =
    skip ();
    let start = !pos in
    if signed && !pos < length && (source.[!pos] = '-' || source.[!pos] = '+') then incr pos;
    let digits = !pos in
    while !pos < length && is_digit source.[!pos] do incr pos done;
    if !pos = digits then fail !pos "expected integer";
    match int_of_string_opt (String.sub source start (!pos - start)) with
    | Some n -> n
    | None -> fail start "integer out of range"
  in
  let combine f a b =
    { length = f a.length b.length; mass = f a.mass b.mass; time = f a.time b.time }
  in
  let rec expression () =
    match peek () with
    | Some '(' ->
        expect '(';
        let left = expression () in
        skip ();
        let op_pos = !pos in
        let op = match peek () with
          | Some ('+' | '*' | '/' | '^' as c) -> incr pos; c
          | _ -> fail !pos "expected operator"
        in
        if op = '^' then begin
          let exponent = integer ~signed:true in
          expect ')';
          { length = left.length * exponent; mass = left.mass * exponent; time = left.time * exponent }
        end else begin
          let right = expression () in
          if op = '+' && left <> right then fail op_pos "incompatible dimensions";
          expect ')';
          match op with
          | '+' -> left
          | '*' -> combine ( + ) left right
          | '/' -> combine ( - ) left right
          | _ -> assert false
        end
    | Some c when is_digit c ->
        ignore (integer ~signed:false);
        { length = 0; mass = 0; time = 0 }
    | Some c when is_letter c ->
        let offset, identifier = name () in
        (match Hashtbl.find_opt variables identifier with
         | Some dimension -> dimension
         | None -> fail offset ("unknown variable: " ^ identifier))
    | _ -> fail !pos "expected expression"
  in
  try
    while keyword "var" do
      let offset, identifier = name () in
      if Hashtbl.mem variables identifier then fail offset ("duplicate variable: " ^ identifier);
      expect ':'; expect '[';
      let l = integer ~signed:true in expect ',';
      let m = integer ~signed:true in expect ',';
      let t = integer ~signed:true in expect ']'; expect ';';
      Hashtbl.add variables identifier { length = l; mass = m; time = t }
    done;
    let results = ref [] in
    let count = ref 0 in
    while keyword "check" do
      incr count;
      let dimension = expression () in
      expect ';';
      let canonical = Printf.sprintf "L^%d M^%d T^%d" dimension.length dimension.mass dimension.time in
      results := { dimension; canonical } :: !results
    done;
    skip ();
    if !count = 0 then fail !pos "expected check";
    if !pos <> length then fail !pos "expected check or end of input";
    Ok (List.rev !results)
  with Error error -> Result.Error error
