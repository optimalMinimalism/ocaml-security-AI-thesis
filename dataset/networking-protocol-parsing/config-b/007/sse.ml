type event = {
  data : string;
  event_type : string;
  last_event_id : string;
}

type snapshot = {
  last_event_id : string;
  retry : int64 option;
}

type t = {
  line : Buffer.t;
  mutable skip_lf : bool;
  mutable data_rev : string list;
  mutable event_type : string;
  mutable last_event_id : string;
  mutable retry : int64 option;
  mutable finished : bool;
}

let create () = {
  line = Buffer.create 128;
  skip_lf = false;
  data_rev = [];
  event_type = "";
  last_event_id = "";
  retry = None;
  finished = false;
}

let snapshot t : snapshot =
  { last_event_id = t.last_event_id; retry = t.retry }

let parse_retry s =
  let length = String.length s in
  if length = 0 then None
  else
    let rec loop i n =
      if i = length then Some n
      else
        let c = s.[i] in
        if c < '0' || c > '9' then None
        else
          let digit = Int64.of_int (Char.code c - Char.code '0') in
          let limit = Int64.div (Int64.sub Int64.max_int digit) 10L in
          if Int64.compare n limit > 0 then None
          else loop (i + 1) (Int64.add (Int64.mul n 10L) digit)
    in
    loop 0 0L

let process_line t line =
  if line = "" then begin
    let result =
      match t.data_rev with
      | [] -> None
      | data_rev ->
          Some {
            data = String.concat "\n" (List.rev data_rev);
            event_type = (if t.event_type = "" then "message" else t.event_type);
            last_event_id = t.last_event_id;
          }
    in
    t.data_rev <- [];
    t.event_type <- "";
    result
  end else if line.[0] = ':' then None
  else begin
    let field, value =
      match String.index_opt line ':' with
      | None -> line, ""
      | Some i ->
          let start = i + 1 in
          let start =
            if start < String.length line && line.[start] = ' ' then start + 1
            else start
          in
          String.sub line 0 i, String.sub line start (String.length line - start)
    in
    (match field with
     | "data" -> t.data_rev <- value :: t.data_rev
     | "event" -> t.event_type <- value
     | "id" ->
         if not (String.contains value '\000') then t.last_event_id <- value
     | "retry" ->
         (match parse_retry value with
          | Some n -> t.retry <- Some n
          | None -> ())
     | _ -> ());
    None
  end

let feed t fragment =
  if t.finished then invalid_arg "Sse.feed: stream already finished";
  let events = ref [] in
  let end_line () =
    let line = Buffer.contents t.line in
    Buffer.clear t.line;
    match process_line t line with
    | None -> ()
    | Some event -> events := event :: !events
  in
  String.iter (fun c ->
    if t.skip_lf && c = '\n' then t.skip_lf <- false
    else begin
      t.skip_lf <- false;
      match c with
      | '\r' -> end_line (); t.skip_lf <- true
      | '\n' -> end_line ()
      | _ -> Buffer.add_char t.line c
    end
  ) fragment;
  List.rev !events

let finish t =
  if t.finished then invalid_arg "Sse.finish: stream already finished";
  t.finished <- true;
  if Buffer.length t.line > 0 then begin
    let line = Buffer.contents t.line in
    Buffer.clear t.line;
    ignore (process_line t line)
  end;
  t.data_rev <- [];
  t.event_type <- ""
