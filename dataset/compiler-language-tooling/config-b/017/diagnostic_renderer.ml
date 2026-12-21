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
  start_position : position;
  end_position : position;
}

type source_line = { first : int; last : int; next : int; text : string }
type indexed = { lines : source_line array; positions : position array }

let validate_config c =
  if c.context_lines <  0 || c.tab_width <= 0 then
    invalid_arg "Diagnostic_renderer: invalid configuration"

let index_source c source =
  let n = String.length source in
  let positions = Array.make (n + 1) { line = 1; column = 1 } in
  let lines = ref [] in
  let start = ref 0 and i = ref 0 and line = ref 1 and col = ref 0 in
  let text = Buffer.create 80 in
  let finish last next =
    lines := { first = !start; last; next; text = Buffer.contents text } :: !lines;
    Buffer.clear text;
    start := next;
    incr line;
    col := 0
  in
  while !i < n do
    positions.(!i) <- { line = !line; column = !col + 1 };
    if source.[!i] = '\r' && !i + 1 < n && source.[!i + 1] = '\n' then begin
      positions.(!i + 1) <- { line = !line; column = !col + 1 };
      finish !i (!i + 2);
      i := !i + 2
    end else if source.[!i] = '\n' then begin
      finish !i (!i + 1);
      incr i
    end else begin
      if source.[!i] = '\t' then begin
        let width = c.tab_width - (!col mod c.tab_width) in
        Buffer.add_string text (String.make width ' ');
        col := !col + width
      end else begin
        Buffer.add_char text source.[!i];
        incr col
      end;
      incr i
    end
  done;
  positions.(n) <- { line = !line; column = !col + 1 };
  lines := { first = !start; last = n; next = n; text = Buffer.contents text } :: !lines;
  { lines = Array.of_list (List.rev !lines); positions }

let locate indexed source diagnostic =
  if diagnostic.annotations = [] then
    invalid_arg "Diagnostic_renderer: diagnostic has no annotations";
  let n = String.length source in
  List.map (fun annotation ->
    if annotation.start_offset < 0 || annotation.end_offset < annotation.start_offset
       || annotation.end_offset > n then
      invalid_arg "Diagnostic_renderer: invalid annotation interval";
    { annotation;
      start_position = indexed.positions.(annotation.start_offset);
      end_position = indexed.positions.(annotation.end_offset) }
  ) diagnostic.annotations

let locate_annotations config source diagnostic =
  validate_config config;
  locate (index_source config source) source diagnostic

(* An exclusive end at the beginning of a later line does not select that
   line. For other ends, including an end inside CRLF, it is selected. *)
let affected_last indexed loc =
  let a = loc.annotation in
  if a.start_offset = a.end_offset then loc.start_position.line
  else
    let end_line = loc.end_position.line in
    if end_line > loc.start_position.line
       && a.end_offset = indexed.lines.(end_line - 1).first
    then end_line - 1 else end_line

let windows config indexed locations =
  let count = Array.length indexed.lines in
  let intervals = List.map (fun loc ->
    let first = loc.start_position.line in
    let last = affected_last indexed loc in
    let left = first - min config.context_lines (first - 1) in
    let right = last + min config.context_lines (count - last) in
    (left, right)) locations in
  let sorted = List.sort compare intervals in
  let rec merge acc = function
    | [] -> List.rev acc
    | (a,b) :: rest ->
      (match acc with
       | (x,y) :: tail when a <= y || (y < count && a = y + 1) ->
         merge ((x, max y b) :: tail) rest
       | _ -> merge ((a,b) :: acc) rest)
  in
  merge [] sorted

let render config ~filename ~source diagnostics =
  validate_config config;
  let indexed = index_source config source in
  let output = Buffer.create 256 in
  let add = Buffer.add_string output in
  let render_one diagnostic =
    let locations = locate indexed source diagnostic in
    let ranges = windows config indexed locations in
    let max_line = List.fold_left (fun m (_, b) -> max m b) 1 ranges in
    let width = String.length (string_of_int max_line) in
    let blank = String.make width ' ' in
    let first = List.hd locations in
    let severity = match diagnostic.severity with Error -> "error" | Warning -> "warning" in
    add (Printf.sprintf "%s[%s]: %s\n --> %s:%d:%d\n" severity diagnostic.code
      diagnostic.message filename first.start_position.line first.start_position.column);
    List.iteri (fun window_index (lo, hi) ->
      if window_index > 0 then add (blank ^ " | ...\n");
      for line_number = lo to hi do
        let line = indexed.lines.(line_number - 1) in
        add (Printf.sprintf "%*d | %s\n" width line_number line.text);
        List.iter (fun loc ->
          let last_line = affected_last indexed loc in
          if line_number >= loc.start_position.line && line_number <= last_line then begin
            let a = loc.annotation in
            let start_col = if line_number = loc.start_position.line
              then loc.start_position.column - 1 else 0 in
            let end_col = if line_number = loc.end_position.line
              then loc.end_position.column - 1 else String.length line.text in
            let count = max 1 (end_col - start_col) in
            add (blank ^ " | " ^ String.make start_col ' ' ^ String.make count '^');
            if line_number = last_line then add (" " ^ a.message);
            add "\n"
          end
        ) locations
      done
    ) ranges
  in
  List.iteri (fun i diagnostic ->
    if i > 0 then add "\n";
    render_one diagnostic
  ) diagnostics;
  Buffer.contents output
