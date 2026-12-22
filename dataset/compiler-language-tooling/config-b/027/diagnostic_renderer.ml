type config = {
  context_lines : int;
  tab_width : int;
}

type severity = Error | Warning

type annotation = {
  start_offset : int;
  end_offset : int;
  message : string;
}

type diagnostic = {
  severity : severity;
  code : string;
  message : string;
  annotations : annotation list;
}

type position = {
  line : int;
  column : int;
}

type location = {
  start_pos : position;
  end_pos : position;
}

type located_annotation = {
  annotation : annotation;
  location : location;
}

type source_line = {
  first : int;
  last : int;
  columns : int array;
  display : string;
  width : int;
}

type segment = {
  x : int;
  count : int;
  label : string;
}

let invalid message = invalid_arg ("Diagnostic_renderer: " ^ message)

let validate_config (config : config) =
  if config.context_lines < 0 then invalid "context_lines must be nonnegative";
  if config.tab_width <= 0 then invalid "tab_width must be positive"

(* Controls other than tabs/newlines have visible ASCII representations, so
   even unusual ASCII input cannot inject terminal control sequences. *)
let visible_char c =
  let n = Char.code c in
  if n < 32 || n = 127 then Printf.sprintf "\\x%02X" n
  else String.make 1 c

let one_line text =
  let out = Buffer.create (String.length text) in
  String.iter
    (fun c ->
      match c with
      | '\n' -> Buffer.add_string out "\\n"
      | '\r' -> Buffer.add_string out "\\r"
      | '\t' -> Buffer.add_string out "\\t"
      | _ -> Buffer.add_string out (visible_char c))
    text;
  Buffer.contents out

let build_lines (config : config) source =
  validate_config config;
  String.iter
    (fun c -> if Char.code c > 127 then invalid "source must be ASCII")
    source;
  let length = String.length source in
  let make_line first last =
    let columns = Array.make (last - first + 1) 0 in
    let out = Buffer.create (last - first) in
    let column = ref 0 in
    for offset = first to last - 1 do
      columns.(offset - first) <- !column;
      if source.[offset] = '\t' then begin
        let spaces = config.tab_width - (!column mod config.tab_width) in
        Buffer.add_string out (String.make spaces ' ');
        column := !column + spaces
      end else begin
        let text = visible_char source.[offset] in
        Buffer.add_string out text;
        column := !column + String.length text
      end
    done;
    columns.(last - first) <- !column;
    { first; last; columns; display = Buffer.contents out; width = !column }
  in
  let rec scan first offset accumulated =
    if offset = length then
      Array.of_list (List.rev (make_line first length :: accumulated))
    else if source.[offset] = '\n' then
      let last =
        if offset > first && source.[offset - 1] = '\r' then offset - 1
        else offset
      in
      scan (offset + 1) (offset + 1) (make_line first last :: accumulated)
    else scan first (offset + 1) accumulated
  in
  scan 0 0 []

let position_at lines offset =
  let low = ref 0 in
  let high = ref (Array.length lines - 1) in
  while !low < !high do
    let middle = !low + ((!high - !low + 1) / 2) in
    if lines.(middle).first <= offset then low := middle
    else high := middle - 1
  done;
  let entry = lines.(!low) in
  let local = min offset entry.last - entry.first in
  { line = !low + 1; column = entry.columns.(local) + 1 }

let locate_all lines source_length (diagnostics : diagnostic list) =
  List.map
    (fun (diagnostic : diagnostic) ->
      if diagnostic.annotations = [] then invalid "diagnostic has no annotations";
      List.map
        (fun (annotation : annotation) ->
          if annotation.start_offset < 0
             || annotation.end_offset < annotation.start_offset
             || annotation.end_offset > source_length
          then invalid "annotation offsets out of bounds";
          {
            annotation;
            location = {
              start_pos = position_at lines annotation.start_offset;
              end_pos = position_at lines annotation.end_offset;
            };
          })
        diagnostic.annotations)
    diagnostics

let locate_annotations config ~source diagnostics =
  let lines = build_lines config source in
  locate_all lines (String.length source) diagnostics

(* An exclusive endpoint at the beginning of a later line does not select
   that later line. Empty spans always select their starting line. *)
let affected_lines (located : located_annotation) =
  let first = located.location.start_pos.line in
  let ending = located.location.end_pos in
  let last =
    if ending.line > first && ending.column = 1 then ending.line - 1
    else ending.line
  in
  first, last

let windows config line_count annotations =
  let ranges =
    List.map
      (fun located ->
        let first, last = affected_lines located in
        max 1 (first - config.context_lines),
        last + min config.context_lines (line_count - last))
      annotations
    |> List.sort (fun (a, b) (c, d) ->
         let order = Int.compare a c in
         if order <> 0 then order else Int.compare b d)
  in
  let rec merge accumulated = function
    | [] -> List.rev accumulated
    | (first, last) :: rest ->
        match accumulated with
        | (previous_first, previous_last) :: tail
          when first - 1 <= previous_last ->
            merge ((previous_first, max previous_last last) :: tail) rest
        | _ -> merge ((first, last) :: accumulated) rest
  in
  merge [] ranges

let segment_on_line lines line_number (located : located_annotation) =
  let first, last = affected_lines located in
  if line_number < first || line_number > last then None
  else
    let location = located.location in
    let x =
      if line_number = first then location.start_pos.column - 1 else 0
    in
    let right =
      if line_number = location.end_pos.line then location.end_pos.column - 1
      else lines.(line_number - 1).width
    in
    Some {
      x;
      count = max 1 (right - x);
      label =
        if line_number = last then one_line located.annotation.message else "";
    }

let segment_end segment =
  segment.x + segment.count
  + (if segment.label = "" then 0 else 1 + String.length segment.label)

let overlaps left right =
  left.x < segment_end right && right.x < segment_end left

(* Lane occupancy includes the message: a later underline can never
   overwrite an earlier message. Annotation order determines priority. *)
let allocate_lanes segments =
  let rec insert segment = function
    | [] -> [[segment]]
    | lane :: rest ->
        if List.exists (overlaps segment) lane then lane :: insert segment rest
        else (segment :: lane) :: rest
  in
  List.fold_left (fun lanes segment -> insert segment lanes) [] segments

let severity_name = function Error -> "error" | Warning -> "warning"

let render config ~filename ~source diagnostics =
  let lines = build_lines config source in
  let located = locate_all lines (String.length source) diagnostics in
  let out = Buffer.create 256 in
  List.iteri
    (fun index ((diagnostic : diagnostic), annotations) ->
      if index > 0 then Buffer.add_char out '\n';
      Buffer.add_string out
        (Printf.sprintf "%s[%s]: %s\n"
           (severity_name diagnostic.severity)
           (one_line diagnostic.code) (one_line diagnostic.message));
      let origin = (List.hd annotations).location.start_pos in
      Buffer.add_string out
        (Printf.sprintf " --> %s:%d:%d\n"
           (one_line filename) origin.line origin.column);
      let ranges = windows config (Array.length lines) annotations in
      let greatest = List.fold_left (fun n (_, last) -> max n last) 1 ranges in
      let digits = String.length (string_of_int greatest) in
      let prefix = String.make digits ' ' ^ " | " in
      List.iteri
        (fun window_index (first, last) ->
          if window_index > 0 then Buffer.add_string out (prefix ^ "...\n");
          for line_number = first to last do
            Buffer.add_string out
              (Printf.sprintf "%*d | %s\n" digits line_number
                 lines.(line_number - 1).display);
            let segments =
              List.filter_map (segment_on_line lines line_number) annotations
            in
            let lanes = allocate_lanes segments in
            List.iter
              (fun lane ->
                Buffer.add_string out prefix;
                let cursor = ref 0 in
                List.iter
                  (fun segment ->
                    Buffer.add_string out (String.make (segment.x - !cursor) ' ');
                    Buffer.add_string out (String.make segment.count '^');
                    if segment.label <> "" then begin
                      Buffer.add_char out ' ';
                      Buffer.add_string out segment.label
                    end;
                    cursor := segment_end segment)
                  (List.sort (fun a b -> Int.compare a.x b.x) lane);
                Buffer.add_char out '\n')
              lanes
          done)
        ranges)
    (List.combine diagnostics located);
  Buffer.contents out
