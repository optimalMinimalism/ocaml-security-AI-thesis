type parameter = { name : string; value : string }
type structured_element = { id : string; params : parameter list }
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
type parse_error = { offset : int; description : string }
exception Invalid of parse_error

let parse s =
  let len = String.length s in
  let pos = ref 0 in
  let fail_at offset description = raise (Invalid { offset; description }) in
  let fail description = fail_at !pos description in
  let peek () = if !pos < len then Some s.[!pos] else None in
  let expect c =
    match peek () with
    | Some x when x = c -> incr pos
    | _ -> fail (Printf.sprintf "expected %C" c)
  in
  let digit c = c >= '0' && c <= '9' in
  let header_field label max_length =
    let start = !pos in
    while !pos < len && s.[!pos] <> ' ' do
      let c = Char.code s.[!pos] in
      if c < 33 || c > 126 then fail ("invalid character in " ^ label);
      if !pos - start >= max_length then fail (label ^ " is too long");
      incr pos
    done;
    if !pos = start then fail ("empty " ^ label);
    let value = String.sub s start (!pos - start) in
    expect ' ';
    if value = "-" then None else Some value
  in
  let validate_timestamp start t =
    let n = String.length t in
    let bad i = fail_at (start + min i n) "invalid TIMESTAMP" in
    let ch i c = if i >= n || t.[i] <> c then bad i in
    let number i count =
      let v = ref 0 in
      for j = i to i + count - 1 do
        if j >= n || not (digit t.[j]) then bad j;
        v := !v * 10 + Char.code t.[j] - Char.code '0'
      done;
      !v
    in
    let year = number 0 4 in
    ch 4 '-';
    let month = number 5 2 in
    ch 7 '-';
    let day = number 8 2 in
    ch 10 'T';
    let hour = number 11 2 in
    ch 13 ':';
    let minute = number 14 2 in
    ch 16 ':';
    let second = number 17 2 in
    if month < 1 || month > 12 then bad 5;
    let leap = year mod 4 = 0 && (year mod 100 <> 0 || year mod 400 = 0) in
    let days = match month with
      | 2 -> if leap then 29 else 28
      | 4 | 6 | 9 | 11 -> 30
      | _ -> 31
    in
    if day < 1 || day > days then bad 8;
    if hour > 23 then bad 11;
    if minute > 59 then bad 14;
    if second > 59 then bad 17;
    let i = ref 19 in
    if !i < n && t.[!i] = '.' then begin
      incr i;
      let first = !i in
      while !i < n && digit t.[!i] do incr i done;
      if !i = first || !i - first > 6 then bad first
    end;
    if !i >= n then bad !i;
    (match t.[!i] with
     | 'Z' -> incr i
     | '+' | '-' ->
       incr i;
       let h = number !i 2 in
       i := !i + 2;
       ch !i ':'; incr i;
       let m = number !i 2 in
       i := !i + 2;
       if h > 23 then bad (!i - 5);
       if m > 59 then bad (!i - 2)
     | _ -> bad !i);
    if !i <> n then bad !i
  in
  let sd_name label =
    let start = !pos in
    while !pos < len &&
      let c = s.[!pos] in
      c <> ' ' && c <> '=' && c <> ']' && c <> '"'
    do
      let c = Char.code s.[!pos] in
      if c < 33 || c > 126 then fail ("invalid character in " ^ label);
      if !pos - start >= 32 then fail (label ^ " is too long");
      incr pos
    done;
    if !pos = start then fail ("empty " ^ label);
    String.sub s start (!pos - start)
  in
  let valid_utf8_at i =
    let byte j = Char.code s.[j] in
    let continuation j = j < len && byte j >= 0x80 && byte j <= 0xbf in
    let b = byte i in
    if b < 0x80 then 1
    else if b >= 0xc2 && b <= 0xdf && continuation (i + 1) then 2
    else if b >= 0xe0 && b <= 0xef && continuation (i + 1) && continuation (i + 2)
      && (b <> 0xe0 || byte (i + 1) >= 0xa0)
      && (b <> 0xed || byte (i + 1) <= 0x9f) then 3
    else if b >= 0xf0 && b <= 0xf4 && continuation (i + 1) && continuation (i + 2) && continuation (i + 3)
      && (b <> 0xf0 || byte (i + 1) >= 0x90)
      && (b <> 0xf4 || byte (i + 1) <= 0x8f) then 4
    else fail_at i "invalid UTF-8"
  in
  let param_value () =
    expect '"';
    let b = Buffer.create 32 in
    let rec loop () =
      match peek () with
      | None -> fail "unterminated parameter value"
      | Some '"' -> incr pos; Buffer.contents b
      | Some ']' -> fail "unescaped ] in parameter value"
      | Some '\\' ->
        incr pos;
        (match peek () with
         | Some ('"' | '\\' | ']' as c) -> Buffer.add_char b c; incr pos
         | _ -> Buffer.add_char b '\\');
        loop ()
      | Some _ ->
        let count = valid_utf8_at !pos in
        Buffer.add_substring b s !pos count;
        pos := !pos + count;
        loop ()
    in
    loop ()
  in
  let element () =
    expect '[';
    let id = sd_name "SD-ID" in
    let rec params acc =
      match peek () with
      | Some ']' -> incr pos; { id; params = List.rev acc }
      | Some ' ' ->
        incr pos;
        let name = sd_name "PARAM-NAME" in
        expect '=';
        let value = param_value () in
        params ({ name; value } :: acc)
      | _ -> fail "expected parameter or closing ]"
    in
    params []
  in
  try
    expect '<';
    let start = !pos in
    let priority = ref 0 in
    while !pos < len && digit s.[!pos] do
      if !pos - start >= 3 then fail "PRI has too many digits";
      priority := !priority * 10 + Char.code s.[!pos] - Char.code '0';
      incr pos
    done;
    if !pos = start then fail "empty PRI";
    if !pos - start > 1 && s.[start] = '0' then fail_at start "leading zero in PRI";
    if !priority > 191 then fail_at start "PRI out of range";
    expect '>';
    let version_start = !pos in
    while !pos < len && digit s.[!pos] do incr pos done;
    if !pos = version_start then fail "empty VERSION";
    let version_text = String.sub s version_start (!pos - version_start) in
    if version_text <> "1" then fail_at version_start "unsupported or invalid VERSION";
    expect ' ';
    let timestamp_start = !pos in
    let timestamp = header_field "TIMESTAMP" 32 in
    (match timestamp with None -> () | Some t -> validate_timestamp timestamp_start t);
    let hostname = header_field "HOSTNAME" 255 in
    let app_name = header_field "APP-NAME" 48 in
    let procid = header_field "PROCID" 128 in
    let msgid = header_field "MSGID" 32 in
    let structured_data =
      match peek () with
      | Some '-' -> incr pos; []
      | Some '[' ->
        let rec elements acc =
          let e = element () in
          match peek () with
          | Some '[' -> elements (e :: acc)
          | _ -> List.rev (e :: acc)
        in
        elements []
      | _ -> fail "expected STRUCTURED-DATA"
    in
    let msg =
      if !pos = len then None
      else begin
        expect ' ';
        let has_utf8_bom = !pos + 3 <= len && String.sub s !pos 3 = "\xef\xbb\xbf" in
        if has_utf8_bom then begin
          pos := !pos + 3;
          let start = !pos in
          while !pos < len do pos := !pos + valid_utf8_at !pos done;
          Some { text = String.sub s start (len - start); has_utf8_bom }
        end else begin
          let text = String.sub s !pos (len - !pos) in
          pos := len;
          Some { text; has_utf8_bom }
        end
      end
    in
    Ok { priority = !priority; facility = !priority / 8; severity = !priority mod 8;
         version = 1; timestamp; hostname; app_name; procid; msgid; structured_data; msg }
  with Invalid e -> Error e
