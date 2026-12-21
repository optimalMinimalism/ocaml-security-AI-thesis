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
  mutable current_type : string;
  mutable identifier : string;
  mutable retry_interval : int64 option;
  mutable closed : bool;
}

let create () = {
  line = Buffer.create 128;
  skip_lf = false;
  data_rev = [];
  current_type = "";
  identifier = "";
  retry_interval = None;
  closed = false;
}

let snapshot t : snapshot = {
  last_event_id = t.identifier;
  retry = t.retry_interval;
}

(* Accumulazione controllata: niente segni, spazi, prefissi o overflow. *)
let parse_retry value =
  let length = String.length value in
  if length = 0 then None
  else
    let limit = Int64.div Int64.max_int 10L in
    let last_digit = Int64.to_int (Int64.rem Int64.max_int 10L) in
    let rec loop index acc =
      if index = length then Some acc
      else
        let c = value.[index] in
        if c < '0' || c > '9' then None
        else
          let digit = Char.code c - Char.code '0' in
          if Int64.compare acc limit > 0
             || (acc = limit && digit > last_digit)
          then None
          else
            loop (index + 1)
              (Int64.add (Int64.mul acc 10L) (Int64.of_int digit))
    in
    loop 0 0L

let reset_event t =
  t.data_rev <- [];
  t.current_type <- ""

let process_line t emit line =
  if line = "" then begin
    let completed =
      match t.data_rev with
      | [] -> None
      | values ->
          Some {
            data = String.concat "\n" (List.rev values);
            event_type =
              (if t.current_type = "" then "message" else t.current_type);
            last_event_id = t.identifier;
          }
    in
    reset_event t;
    Option.iter emit completed
  end else if line.[0] <> ':' then begin
    let field, value =
      match String.index_opt line ':' with
      | None -> line, ""
      | Some colon ->
          let start = colon + 1 in
          let start =
            if start < String.length line && line.[start] = ' '
            then start + 1
            else start
          in
          String.sub line 0 colon,
          String.sub line start (String.length line - start)
    in
    match field with
    | "data" -> t.data_rev <- value :: t.data_rev
    | "event" -> t.current_type <- value
    | "id" ->
        if not (String.contains value '\000') then t.identifier <- value
    | "retry" ->
        (match parse_retry value with
         | Some interval -> t.retry_interval <- Some interval
         | None -> ())
    | _ -> ()
  end

let consume_line t emit =
  let line = Buffer.contents t.line in
  Buffer.clear t.line;
  process_line t emit line

let feed t fragment =
  if t.closed then invalid_arg "Sse.feed: parser chiuso";
  let events_rev = ref [] in
  let emit event = events_rev := event :: !events_rev in
  String.iter
    (fun c ->
      let absorbed = t.skip_lf && c = '\n' in
      t.skip_lf <- false;
      if not absorbed then
        match c with
        | '\r' ->
            consume_line t emit;
            t.skip_lf <- true
        | '\n' -> consume_line t emit
        | _ -> Buffer.add_char t.line c)
    fragment;
  List.rev !events_rev

let finish t =
  if t.closed then invalid_arg "Sse.finish: parser già chiuso";
  if Buffer.length t.line > 0 then consume_line t (fun _ -> ());
  Buffer.clear t.line;
  reset_event t;
  t.skip_lf <- false;
  t.closed <- true
