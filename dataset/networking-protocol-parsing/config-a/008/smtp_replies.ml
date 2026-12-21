type reply = { code : int; texts : string list }

type error_reason =
  | Invalid_code
  | Invalid_separator
  | Unexpected_lf
  | Expected_lf
  | Inconsistent_code of { expected : int; actual : int }
  | Truncated_line
  | Unterminated_multiline

type parse_error = { reason : error_reason; offset : int }
type item = Reply of reply | Error of parse_error

type status = Active | Failed | Closed

type t = {
  mutable status : status;
  mutable offset : int;
  mutable line_start : int;
  line : Buffer.t;
  mutable pending_cr : bool;
  mutable multiline : (int * string list) option;
}

let create () =
  { status = Active; offset = 0; line_start = 0; line = Buffer.create 128;
    pending_cr = false; multiline = None }

let feed t fragment =
  if t.status <> Active then []
  else begin
    let items = ref [] in
    let fail reason offset =
      t.status <- Failed;
      items := Error { reason; offset } :: !items
    in
    let complete_line () =
      let line = Buffer.contents t.line in
      Buffer.clear t.line;
      let code =
        (Char.code line.[0] - Char.code '0') * 100
        + (Char.code line.[1] - Char.code '0') * 10
        + Char.code line.[2] - Char.code '0'
      in
      let text = String.sub line 4 (String.length line - 4) in
      let previous = match t.multiline with None -> [] | Some (_, texts) -> texts in
      if line.[3] = '-' then t.multiline <- Some (code, text :: previous)
      else begin
        t.multiline <- None;
        items := Reply { code; texts = List.rev (text :: previous) } :: !items
      end;
      t.line_start <- t.offset + 1
    in
    let i = ref 0 in
    while !i < String.length fragment && t.status = Active do
      let c = fragment.[!i] in
      let pos = t.offset in
      if t.pending_cr then begin
        if c <> '\n' then fail Expected_lf pos
        else begin
          t.pending_cr <- false;
          if Buffer.length t.line < 3 then fail Invalid_code pos
          else if Buffer.length t.line < 4 then fail Invalid_separator pos
          else complete_line ()
        end
      end else if c = '\n' then fail Unexpected_lf pos
      else if c = '\r' then t.pending_cr <- true
      else begin
        let n = Buffer.length t.line in
        if n < 3 && (c < '0' || c > '9' || (n = 0 && (c < '2' || c > '5'))) then
          fail Invalid_code pos
        else if n = 3 && c <> ' ' && c <> '-' then fail Invalid_separator pos
        else begin
          Buffer.add_char t.line c;
          if n = 2 then begin
            let s = Buffer.contents t.line in
            let code = (Char.code s.[0] - 48) * 100 + (Char.code s.[1] - 48) * 10 + Char.code s.[2] - 48 in
            match t.multiline with
            | Some (expected, _) when code <> expected ->
                fail (Inconsistent_code { expected; actual = code }) t.line_start
            | _ -> ()
          end
        end
      end;
      t.offset <- t.offset + 1;
      incr i
    done;
    List.rev !items
  end

let finish t =
  match t.status with
  | Failed | Closed -> t.status <- Closed; []
  | Active ->
      t.status <- Closed;
      if t.pending_cr || Buffer.length t.line > 0 then
        [Error { reason = Truncated_line; offset = t.offset }]
      else match t.multiline with
        | Some _ -> [Error { reason = Unterminated_multiline; offset = t.offset }]
        | None -> []
