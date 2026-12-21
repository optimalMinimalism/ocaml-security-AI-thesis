type severity = Error | Warning

type annotation = { start_offset : int; end_offset : int; message : string }
type diagnostic = {
  severity : severity;
  code : string;
  message : string;
  annotations : annotation list;
}
type config = { context_lines : int; tab_width : int }
type position = { line : int; column : int }
type located_annotation = {
  annotation : annotation;
  start_pos : position;
  end_pos : position;
}

type source_line = { start : int; content_end : int; next : int; text : string }

let validate_config c =
  if c.context_lines <  0 || c.tab_width <= 0 then
    invalid_arg "Diagnostic_renderer: invalid configuration"

let lines_of_source source =
  let n = String.length source in
  let rec scan start i acc =
    if i = n then
      Array.of_list (List.rev ({ start; content_end = n; next = n;
                                text = String.sub source start (n - start) } :: acc))
    else if source.[i] = '\n' || (source.[i] = '\r' && i + 1 < n && source.[i + 1] = '\n') then
      let next = if source.[i] = '\r' then i + 2 else i + 1 in
      let line = { start; content_end = i; next; text = String.sub source start (i - start) } in
      scan next next (line :: acc)
    else scan start (i + 1) acc
  in
  scan 0 0 []

let advance tab col ch = if ch = '\t' then col + tab - (col mod tab) else col + 1

let visual_width tab s =
  let col = ref 0 in
  String.iter (fun ch -> col := advance tab !col ch) s;
  !col

let position tab lines offset =
  let lo = ref 0 and hi = ref (Array.length lines - 1) in
  while !lo < !hi do
    let mid = (!lo + !hi + 1) / 2 in
    if lines.(mid).start <= offset then lo := mid else hi := mid - 1
  done;
  let l = lines.(!lo) in
  let stop = min offset l.content_end in
  let col = ref 0 in
  for i = 0 to stop - l.start - 1 do
    col := advance tab !col l.text.[i]
  done;
  { line = !lo + 1; column = !col + 1 }

let locate_with_lines config source lines annotations =
  let n = String.length source in
  List.map (fun annotation ->
    if annotation.start_offset < 0 || annotation.end_offset < annotation.start_offset || annotation.end_offset > n then
      invalid_arg "Diagnostic_renderer: invalid annotation range";
    { annotation;
      start_pos = position config.tab_width lines annotation.start_offset;
      end_pos = position config.tab_width lines annotation.end_offset }) annotations

let locate_annotations config source annotations =
  validate_config config;
  locate_with_lines config source (lines_of_source source) annotations

let expand tab s =
  let b = Buffer.create (String.length s) in
  let col = ref 0 in
  String.iter (fun ch ->
    let next = advance tab !col ch in
    if ch = '\t' then Buffer.add_string b (String.make (next - !col) ' ')
    else Buffer.add_char b ch;
    col := next) s;
  Buffer.contents b

type segment = { row : int; left : int; right : int; label : string option }

let segments tab lines loc =
  let a = loc.annotation in
  if a.start_offset = a.end_offset then
    [{ row = loc.start_pos.line; left = loc.start_pos.column - 1;
       right = loc.start_pos.column; label = Some a.message }]
  else begin
    let pieces = ref [] in
    Array.iteri (fun i l ->
      (* A newline belongs to its preceding row. *)
      if a.start_offset < l.next && a.end_offset > l.start then begin
        let from_byte = max l.start (min l.content_end a.start_offset) in
        let to_byte = max l.start (min l.content_end a.end_offset) in
        let left = (position tab lines from_byte).column - 1 in
        let right = (position tab lines to_byte).column - 1 in
        pieces := { row = i + 1; left; right = max (left + 1) right; label = None } :: !pieces
      end) lines;
    let ordered = List.rev !pieces in
    let ordered = if ordered = [] then
      [{ row = loc.start_pos.line; left = loc.start_pos.column - 1;
         right = loc.start_pos.column; label = None }]
      else ordered in
    let rec label_last = function
      | [] -> []
      | [x] -> [{ x with label = Some a.message }]
      | x :: xs -> x :: label_last xs
    in
    label_last ordered
  end

let render config ~filename ~source diagnostics =
  validate_config config;
  let lines = lines_of_source source in
  let count = Array.length lines in
  let width = String.length (string_of_int count) in
  let out = Buffer.create 256 in
  let emit fmt = Printf.ksprintf (Buffer.add_string out) fmt in
  let render_one d =
    if d.annotations = [] then invalid_arg "Diagnostic_renderer: diagnostic has no annotations";
    let located = locate_with_lines config source lines d.annotations in
    let rows = Array.make count [] in
    (* Each row stores lanes as occupied intervals and ordered segments. *)
    List.iter (fun loc ->
      List.iter (fun seg ->
        let occupied_end = seg.right + (match seg.label with None -> 0 | Some m -> 1 + String.length m) in
        let rec insert = function
          | [] -> [[(seg.left, occupied_end, seg)]]
          | lane :: rest ->
              if List.for_all (fun (l, r, _) -> occupied_end <= l || seg.left >= r) lane then
                (lane @ [(seg.left, occupied_end, seg)]) :: rest
              else lane :: insert rest
        in
        rows.(seg.row - 1) <- insert rows.(seg.row - 1))
        (segments config.tab_width lines loc)) located;
    let selected = Array.make count false in
    Array.iteri (fun i lanes ->
      if lanes <> [] then begin
        let first = max 0 (i - min i config.context_lines) in
        let last = i + min (count - 1 - i) config.context_lines in
        for j = first to last do selected.(j) <- true done
      end) rows;
    emit "%s[%s]: %s\n --> %s\n"
      (match d.severity with Error -> "error" | Warning -> "warning") d.code d.message filename;
    let previous = ref (-1) in
    Array.iteri (fun i line -> if selected.(i) then begin
      if !previous >= 0 && i > !previous + 1 then emit " %*s | ...\n" width "";
      emit " %*d | %s\n" width (i + 1) (expand config.tab_width line.text);
      List.iter (fun lane ->
        let lane = List.sort (fun (a, _, _) (b, _, _) -> compare a b) lane in
        emit " %*s | " width "";
        let cursor = ref 0 in
        List.iter (fun (_, _, seg) ->
          emit "%s%s" (String.make (seg.left - !cursor) ' ')
            (String.make (seg.right - seg.left) '^');
          cursor := seg.right;
          match seg.label with
          | None -> ()
          | Some m -> emit " %s" m; cursor := !cursor + 1 + String.length m) lane;
        emit "\n") rows.(i);
      previous := i
    end) lines
  in
  List.iteri (fun i d -> if i > 0 then Buffer.add_char out '\n'; render_one d) diagnostics;
  Buffer.contents out
