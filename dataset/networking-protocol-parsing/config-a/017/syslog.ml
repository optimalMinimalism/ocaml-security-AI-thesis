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
type parse_error = { offset : int; description : string }
exception Invalid of parse_error

let parse s =
  let len = String.length s in
  let pos = ref 0 in
  let fail description = raise (Invalid { offset = !pos; description }) in
  let peek () = if !pos < len then Some s.[!pos] else None in
  let expect c =
    if peek () <> Some c then fail (Printf.sprintf "expected %C" c);
    incr pos
  in
  let digit c = c >= '0' && c <= '9' in
  let printable c = c >= '!' && c <= '~' in
  let field max_length =
    let start = !pos in
    while !pos < len && s.[!pos] <> ' ' do
      if not (printable s.[!pos]) then fail "invalid header character";
      if !pos - start >= max_length then fail "header field too long";
      incr pos
    done;
    if !pos = start then fail "empty header field";
    let value = String.sub s start (!pos - start) in
    expect ' ';
    if value = "-" then None else Some value
  in
  let valid_timestamp t =
    let n = String.length t in
    let digits a b =
      let ok = ref true in
      for i = a to b do if i >= n || not (digit t.[i]) then ok := false done;
      !ok
    in
    let number i count = int_of_string (String.sub t i count) in
    if n < 20 || not (digits 0 3 && digits 5 6 && digits 8 9 && digits 11 12 && digits 14 15 && digits 17 18)
       || t.[4] <> '-' || t.[7] <> '-' || t.[10] <> 'T' || t.[13] <> ':' || t.[16] <> ':' then false
    else
      let year = number 0 4 and month = number 5 2 and day = number 8 2 in
      let hour = number 11 2 and minute = number 14 2 and second = number 17 2 in
      let leap = year mod 4 = 0 && (year mod 100 <> 0 || year mod 400 = 0) in
      let days = [|0;31;(if leap then 29 else 28);31;30;31;30;31;31;30;31;30;31|] in
      if month < 1 || month > 12 || day < 1 || day > days.(month) || hour > 23 || minute > 59 || second > 59 then false
      else
        let i = ref 19 in
        if !i < n && t.[!i] = '.' then begin
          incr i;
          let start = !i in
          while !i < n && digit t.[!i] do incr i done;
          if !i - start < 1 || !i - start > 6 then i := n + 1
        end;
        if !i >= n then false
        else if t.[!i] = 'Z' then !i + 1 = n
        else if (t.[!i] = '+' || t.[!i] = '-') && !i + 6 = n
                && digits (!i + 1) (!i + 2) && t.[!i + 3] = ':' && digits (!i + 4) (!i + 5)
        then number (!i + 1) 2 <= 23 && number (!i + 4) 2 <= 59
        else false
  in
  let sd_name () =
    let start = !pos in
    while !pos < len && printable s.[!pos] && s.[!pos] <> '=' && s.[!pos] <> ']' && s.[!pos] <> '"' do
      if !pos - start >= 32 then fail "structured-data name too long";
      incr pos
    done;
    if !pos = start then fail "expected structured-data name";
    String.sub s start (!pos - start)
  in
  let parameter () =
    let name = sd_name () in
    expect '='; expect '"';
    let value = Buffer.create 32 in
    let rec loop () =
      match peek () with
      | None -> fail "unterminated parameter value"
      | Some '"' -> incr pos
      | Some ']' -> fail "unescaped closing bracket in parameter value"
      | Some '\\' ->
          incr pos;
          (match peek () with
           | Some ('"' | '\\' | ']' as c) -> Buffer.add_char value c; incr pos
           | _ -> Buffer.add_char value '\\');
          loop ()
      | Some c -> Buffer.add_char value c; incr pos; loop ()
    in
    loop ();
    { name; value = Buffer.contents value }
  in
  let element () =
    expect '[';
    let id = sd_name () in
    let rec params acc =
      match peek () with
      | Some ']' -> incr pos; { id; parameters = List.rev acc }
      | Some ' ' -> incr pos; let p = parameter () in params (p :: acc)
      | _ -> fail "expected space or closing bracket in structured data"
    in
    params []
  in
  try
    expect '<';
    let pri_start = !pos in
    while !pos < len && digit s.[!pos] do incr pos done;
    let count = !pos - pri_start in
    if count = 0 || count > 3 || (count > 1 && s.[pri_start] = '0') then fail "invalid PRI";
    let priority = int_of_string (String.sub s pri_start count) in
    if priority > 191 then fail "PRI out of range";
    expect '>';
    let version_start = !pos in
    while !pos < len && digit s.[!pos] do incr pos done;
    if !pos - version_start <> 1 || s.[version_start] <> '1' then fail "unsupported or invalid VERSION";
    expect ' ';
    let timestamp_start = !pos in
    let timestamp = field 32 in
    (match timestamp with Some t when not (valid_timestamp t) -> pos := timestamp_start; fail "invalid TIMESTAMP" | _ -> ());
    let hostname = field 255 in
    let app_name = field 48 in
    let procid = field 128 in
    let msgid = field 32 in
    let structured_data =
      match peek () with
      | Some '-' -> incr pos; []
      | Some '[' ->
          let rec elements acc =
            let e = element () in
            if peek () = Some '[' then elements (e :: acc) else List.rev (e :: acc)
          in elements []
      | _ -> fail "expected structured data"
    in
    let msg =
      if !pos = len then None
      else begin
        expect ' ';
        let has_utf8_bom = !pos + 3 <= len && String.sub s !pos 3 = "\xef\xbb\xbf" in
        if has_utf8_bom then pos := !pos + 3;
        Some { text = String.sub s !pos (len - !pos); has_utf8_bom }
      end
    in
    Ok { priority; facility = priority / 8; severity = priority mod 8; version = 1;
         timestamp; hostname; app_name; procid; msgid; structured_data; msg }
  with Invalid error -> Error error
