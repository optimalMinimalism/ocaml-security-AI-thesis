type config = { context_lines : int; tab_width : int }
type severity = Error | Warning
type annotation = { start_offset : int; end_offset : int; message : string }
type diagnostic = {
  severity : severity;
  code : string;
  message : string;
  annotations : annotation list;
}
type position = { line : int; column : int }
type located_annotation = {
  annotation : annotation;
  start_pos : position;
  end_pos : position;
}

type source_line = {
  first : int;
  stop : int;
  columns : int array;
  expanded : string;
}

let validate_config c =
  if c.context_lines < 0 || c.tab_width <= 0 then
    invalid_arg "Diagnostic_renderer: invalid configuration"

let make_lines c source =
  validate_config c;
  let n = String.length source in
  let make first stop =
    let columns = Array.make (stop - first + 1) 0 in
    let b = Buffer.create (stop - first) in
    let col = ref 0 in
    for i = first to stop - 1 do
      columns.(i - first) <- !col;
      if source.[i] = '\t' then begin
        let width = c.tab_width - (!col mod c.tab_width) in
        Buffer.add_string b (String.make width ' ');
        col := !col + width
      end else begin
        Buffer.add_char b source.[i];
        incr col
      end
    done;
    columns.(stop - first) <- !col;
    { first; stop; columns; expanded = Buffer.contents b }
  in
  let rec scan first i acc =
    if i = n then Array.of_list (List.rev (make first n :: acc))
    else if source.[i] = '\r' && i + 1 < n && source.[i + 1] = '\n' then
      scan (i + 2) (i + 2) (make first i :: acc)
    else if source.[i] = '\n' then
      scan (i + 1) (i + 1) (make first i :: acc)
    else scan first (i + 1) acc
  in
  scan 0 0 []

let position lines offset =
  let lo = ref 0 and hi = ref (Array.length lines - 1) in
  while !lo < !hi do
    let mid = !lo + ((!hi - !lo + 1) / 2) in
    if lines.(mid).first <= offset then lo := mid else hi := mid - 1
  done;
  let l = lines.(!lo) in
  { line = !lo + 1;
    column = l.columns.(min offset l.stop - l.first) + 1 }

let locate lines source_length diagnostics =
  List.map (fun (d : diagnostic) ->
    if d.annotations = [] then
      invalid_arg "Diagnostic_renderer: diagnostic without annotations";
    List.map (fun (a : annotation) ->
      if a.start_offset < 0 || a.end_offset < a.start_offset ||
         a.end_offset > source_length then
        invalid_arg "Diagnostic_renderer: invalid annotation range";
      { annotation = a;
        start_pos = position lines a.start_offset;
        end_pos = position lines a.end_offset }) d.annotations) diagnostics

let locate_annotations c ~source diagnostics =
  let lines = make_lines c source in
  locate lines (String.length source) diagnostics

(* Escape control characters in metadata so they cannot inject terminal lines
   or ANSI sequences. Printable ASCII is preserved. *)
let escape s =
  let b = Buffer.create (String.length s) in
  String.iter (fun ch ->
    match ch with
    | '\n' -> Buffer.add_string b "\\n"
    | '\r' -> Buffer.add_string b "\\r"
    | '\t' -> Buffer.add_string b "\\t"
    | ch when Char.code ch < 32 || Char.code ch >= 127 ->
        Buffer.add_string b (Printf.sprintf "\\x%02X" (Char.code ch))
    | ch -> Buffer.add_char b ch) s;
  Buffer.contents b

let touched_lines lines located =
  let a = located.annotation in
  let last =
    if a.start_offset = a.end_offset then located.start_pos.line
    else (position lines (a.end_offset - 1)).line
  in
  (located.start_pos.line, last)

let windows c lines annotations =
  let count = Array.length lines in
  let intervals = List.map (fun a ->
    let first, last = touched_lines lines a in
    (* Bound before arithmetic to avoid overflowing with large context values. *)
    (first - min c.context_lines (first - 1),
     last + min c.context_lines (count - last))) annotations
    |> List.sort compare
  in
  let rec merge acc = function
    | [] -> List.rev acc
    | (first, last) :: rest ->
        match acc with
        | (old_first, old_last) :: tail
          when first <= old_last || first - old_last = 1 ->
            merge ((old_first, max old_last last) :: tail) rest
        | _ -> merge ((first, last) :: acc) rest
  in
  merge [] intervals

(* A lane contains positioned strings. Reserve the complete printed extent,
   including the message, so messages cannot collide with another underline. *)
let underline_rows lines line_number annotations =
  let l = lines.(line_number - 1) in
  let lanes = ref [] in
  let rec place start text = function
    | [] -> [ref [start, text]]
    | lane :: rest ->
        let stop = start + String.length text in
        let free = List.for_all (fun (other_start, other_text) ->
          stop <= other_start ||
          other_start + String.length other_text <= start) !lane
        in
        if free then begin
          lane := (start, text) :: !lane;
          lane :: rest
        end else lane :: place start text rest
  in
  List.iter (fun located ->
    let first, last = touched_lines lines located in
    if first <= line_number && line_number <= last then begin
      let a = located.annotation in
      let left_offset = max l.first (min l.stop a.start_offset) in
      let right_offset = max l.first (min l.stop a.end_offset) in
      let left = l.columns.(left_offset - l.first) in
      let right = l.columns.(right_offset - l.first) in
      let marks = String.make (max 1 (right - left)) '^' in
      let message = escape a.message in
      let text =
        if line_number = last && message <> "" then marks ^ " " ^ message
        else marks
      in
      lanes := place left text !lanes
    end) annotations;
  List.map (fun lane ->
    let b = Buffer.create 64 in
    let cursor = ref 0 in
    List.iter (fun (start, text) ->
      Buffer.add_string b (String.make (start - !cursor) ' ');
      Buffer.add_string b text;
      cursor := start + String.length text)
      (List.sort (fun (a, _) (b, _) -> compare a b) !lane);
    Buffer.contents b) !lanes

let render c ~file_name ~source diagnostics =
  let lines = make_lines c source in
  let located = locate lines (String.length source) diagnostics in
  let b = Buffer.create 256 in
  List.iteri (fun index ((d : diagnostic), annotations) ->
    if index > 0 then Buffer.add_char b '\n';
    let severity = match d.severity with Error -> "error" | Warning -> "warning" in
    Buffer.add_string b
      (Printf.sprintf "%s[%s]: %s\n" severity (escape d.code) (escape d.message));
    let anchor = (List.hd annotations).start_pos in
    Buffer.add_string b
      (Printf.sprintf "--> %s:%d:%d\n" (escape file_name) anchor.line anchor.column);
    let windows = windows c lines annotations in
    let last_displayed = List.fold_left (fun _ (_, last) -> last) 1 windows in
    let width = String.length (string_of_int last_displayed) in
    let gutter = String.make width ' ' ^ " |" in
    Buffer.add_string b (gutter ^ "\n");
    List.iteri (fun window_index (first, last) ->
      if window_index > 0 then Buffer.add_string b (gutter ^ " ...\n");
      for line_number = first to last do
        Buffer.add_string b
          (Printf.sprintf "%*d | %s\n" width line_number
             lines.(line_number - 1).expanded);
        List.iter (fun row -> Buffer.add_string b (gutter ^ " " ^ row ^ "\n"))
          (underline_rows lines line_number annotations)
      done) windows)
    (List.combine diagnostics located);
  Buffer.contents b
