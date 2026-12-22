type parse_error = { offset : int; description : string }
type parameter = { name : string; value : string }
type structured_element = { id : string; parameters : parameter list }
type msg = { text : string; has_utf8_bom : bool }
type message = {
  priority : int;
  facility : int;
  severity : int;
  version : int;
  timestamp : string option;
  hostname : string option;
  app_name : string option;
  procid : string option;
  msgid : string option;
  structured_data : structured_element list;
  msg : msg option;
}

exception Invalid of parse_error

let fail offset description = raise (Invalid { offset; description })
let digit c = c >= '0' && c <= '9'

(* Validate a UTF-8 scalar and return its byte length. Bounds are exclusive.
   Reject overlong encodings, surrogates and values above U+10FFFF. *)
let utf8_width s pos limit =
  let byte k = Char.code s.[k] in
  let first = byte pos in
  if first < 0x80 then 1
  else begin
    let width, low, high =
      if first >= 0xc2 && first <= 0xdf then (2, 0x80, 0xbf)
      else if first = 0xe0 then (3, 0xa0, 0xbf)
      else if first >= 0xe1 && first <= 0xec then (3, 0x80, 0xbf)
      else if first = 0xed then (3, 0x80, 0x9f)
      else if first >= 0xee && first <= 0xef then (3, 0x80, 0xbf)
      else if first = 0xf0 then (4, 0x90, 0xbf)
      else if first >= 0xf1 && first <= 0xf3 then (4, 0x80, 0xbf)
      else if first = 0xf4 then (4, 0x80, 0x8f)
      else fail pos "Invalid UTF-8 leading byte"
    in
    if pos + width > limit then fail pos "Truncated UTF-8 sequence";
    for k = 1 to width - 1 do
      let lo, hi = if k = 1 then (low, high) else (0x80, 0xbf) in
      let b = byte (pos + k) in
      if b < lo || b > hi then fail (pos + k) "Invalid UTF-8 continuation byte"
    done;
    width
  end

let validate_utf8 s start limit =
  let p = ref start in
  while !p < limit do
    p := !p + utf8_width s !p limit
  done

let validate_timestamp text base =
  let n = String.length text in
  let bad k description = fail (base + k) description in
  let number at count =
    let value = ref 0 in
    for k = at to at + count - 1 do
      if k >= n then bad n "Incomplete timestamp";
      if not (digit text.[k]) then bad k "Expected timestamp digit";
      value := !value * 10 + Char.code text.[k] - Char.code '0'
    done;
    !value
  in
  let literal at c =
    if at >= n then bad n "Incomplete timestamp";
    if text.[at] <> c then bad at "Invalid timestamp separator"
  in
  let bounded at count low high =
    let v = number at count in
    if v < low || v > high then bad at "Timestamp component out of range";
    v
  in
  let year = number 0 4 in
  literal 4 '-';
  let month = bounded 5 2 1 12 in
  literal 7 '-';
  let leap = year mod 4 = 0 && (year mod 100 <> 0 || year mod 400 = 0) in
  let days = match month with
    | 2 -> if leap then 29 else 28
    | 4 | 6 | 9 | 11 -> 30
    | _ -> 31
  in
  ignore (bounded 8 2 1 days);
  literal 10 'T';
  ignore (bounded 11 2 0 23);
  literal 13 ':';
  ignore (bounded 14 2 0 59);
  literal 16 ':';
  ignore (bounded 17 2 0 59);
  let p = ref 19 in
  if !p < n && text.[!p] = '.' then begin
    incr p;
    let start = !p in
    while !p < n && digit text.[!p] do incr p done;
    if !p = start then bad !p "Empty timestamp fraction";
    if !p - start > 6 then bad (start + 6) "Timestamp fraction exceeds six digits"
  end;
  if !p >= n then bad n "Missing timestamp timezone";
  begin match text.[!p] with
  | 'Z' -> incr p
  | '+' | '-' ->
      let start = !p in
      ignore (bounded (start + 1) 2 0 23);
      literal (start + 3) ':';
      ignore (bounded (start + 4) 2 0 59);
      p := start + 6
  | _ -> bad !p "Expected Z or numeric timezone"
  end;
  if !p <> n then bad !p "Unexpected timestamp suffix"

let parse s =
  try
    let n = String.length s in
    let p = ref 0 in
    let expect c =
      if !p >= n then fail !p (Printf.sprintf "Expected %C" c);
      if s.[!p] <> c then fail !p (Printf.sprintf "Expected %C" c);
      incr p
    in
    let field label max_length =
      let start = !p in
      while !p < n && s.[!p] <> ' ' do
        let code = Char.code s.[!p] in
        if code < 33 || code > 126 then fail !p (label ^ " must use printable ASCII");
        if !p - start >= max_length then fail !p (label ^ " is too long");
        incr p
      done;
      if !p = start then fail start ("Empty " ^ label);
      let value = String.sub s start (!p - start) in
      expect ' ';
      (start, value)
    in
    let optional label max_length =
      let _, value = field label max_length in
      if value = "-" then None else Some value
    in
    expect '<';
    let pri_start = !p in
    let priority = ref 0 in
    while !p < n && digit s.[!p] do
      if !p - pri_start >= 3 then fail !p "PRI exceeds three digits";
      priority := !priority * 10 + Char.code s.[!p] - Char.code '0';
      incr p
    done;
    if !p = pri_start then fail !p "Missing PRI";
    if !p - pri_start > 1 && s.[pri_start] = '0' then
      fail pri_start "PRI has a leading zero";
    if !priority > 191 then fail pri_start "PRI must be between 0 and 191";
    expect '>';
    let version_start, version_text = field "VERSION" 3 in
    String.iteri (fun k c ->
      if not (digit c) then fail (version_start + k) "Invalid VERSION digit"
    ) version_text;
    if version_text.[0] = '0' then fail version_start "VERSION must start with a nonzero digit";
    if version_text <> "1" then fail version_start "Only VERSION 1 is supported";
    let timestamp_start, timestamp_text = field "TIMESTAMP" 32 in
    let timestamp =
      if timestamp_text = "-" then None
      else begin
        validate_timestamp timestamp_text timestamp_start;
        Some timestamp_text
      end
    in
    let hostname = optional "HOSTNAME" 255 in
    let app_name = optional "APP-NAME" 48 in
    let procid = optional "PROCID" 128 in
    let msgid = optional "MSGID" 32 in
    let sd_name () =
      let start = !p in
      while !p < n && s.[!p] <> ' ' && s.[!p] <> '=' && s.[!p] <> ']' do
        let c = Char.code s.[!p] in
        if c < 33 || c > 126 || s.[!p] = '"' then fail !p "Invalid SD name character";
        if !p - start >= 32 then fail !p "SD name exceeds 32 bytes";
        incr p
      done;
      if !p = start then fail !p "Empty SD name";
      String.sub s start (!p - start)
    in
    let parameter () =
      let name = sd_name () in
      expect '=';
      expect '"';
      let buf = Buffer.create 32 in
      let closed = ref false in
      while not !closed do
        if !p >= n then fail !p "Unterminated parameter value";
        match s.[!p] with
        | '"' -> incr p; closed := true
        | ']' -> fail !p "Unescaped ] in parameter value"
        | '\\' ->
            if !p + 1 < n &&
               (s.[!p + 1] = '"' || s.[!p + 1] = '\\' || s.[!p + 1] = ']')
            then begin
              Buffer.add_char buf s.[!p + 1];
              p := !p + 2
            end else begin
              Buffer.add_char buf '\\';
              incr p
            end
        | _ ->
            let width = utf8_width s !p n in
            Buffer.add_substring buf s !p width;
            p := !p + width
      done;
      { name; value = Buffer.contents buf }
    in
    let element () =
      expect '[';
      let id = sd_name () in
      let params = ref [] in
      while !p < n && s.[!p] = ' ' do
        incr p;
        let param = parameter () in
        params := param :: !params
      done;
      expect ']';
      { id; parameters = List.rev !params }
    in
    let structured_data =
      if !p < n && s.[!p] = '-' then (incr p; [])
      else begin
        if !p >= n || s.[!p] <> '[' then fail !p "Expected structured data or -";
        let elements = ref [] in
        while !p < n && s.[!p] = '[' do
          let item = element () in
          elements := item :: !elements
        done;
        List.rev !elements
      end
    in
    let msg =
      if !p = n then None
      else begin
        expect ' ';
        let has_utf8_bom =
          n - !p >= 3 && s.[!p] = '\239' &&
          s.[!p + 1] = '\187' && s.[!p + 2] = '\191'
        in
        if has_utf8_bom then begin
          p := !p + 3;
          validate_utf8 s !p n
        end;
        Some { text = String.sub s !p (n - !p); has_utf8_bom }
      end
    in
    Ok {
      priority = !priority;
      facility = !priority / 8;
      severity = !priority mod 8;
      version = 1;
      timestamp; hostname; app_name; procid; msgid; structured_data; msg;
    }
  with Invalid error -> Error error
