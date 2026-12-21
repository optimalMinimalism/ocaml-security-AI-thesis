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
  mutable closed : bool;
}

let create () = {
  line = Buffer.create 128;
  skip_lf = false;
  data_rev = [];
  event_type = "";
  last_event_id = "";
  retry = None;
  closed = false;
}

(* Accetta esclusivamente cifre ASCII e controlla l'overflow prima
   di ogni moltiplicazione. Anche gli zeri iniziali sono consentiti. *)
let decimal_int64 value =
  let length = String.length value in
  if length = 0 then None
  else
    let rec loop index accumulator =
      if index = length then Some accumulator
      else
        let character = value.[index] in
        if character < '0' || character > '9' then None
        else
          let digit = Int64.of_int (Char.code character - Char.code '0') in
          let limit = Int64.div (Int64.sub Int64.max_int digit) 10L in
          if Int64.compare accumulator limit > 0 then None
          else
            loop (index + 1)
              (Int64.add (Int64.mul accumulator 10L) digit)
    in
    loop 0 0L

let reset_event t =
  t.data_rev <- [];
  t.event_type <- ""

let process_line t line =
  if line = "" then begin
    let result =
      match t.data_rev with
      | [] -> None
      | values ->
          Some {
            data = String.concat "\n" (List.rev values);
            event_type =
              (if t.event_type = "" then "message" else t.event_type);
            last_event_id = t.last_event_id;
          }
    in
    reset_event t;
    result
  end else if line.[0] = ':' then None
  else begin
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
    (match field with
     | "data" -> t.data_rev <- value :: t.data_rev
     | "event" -> t.event_type <- value
     | "id" ->
         if not (String.contains value '\000') then
           t.last_event_id <- value
     | "retry" ->
         (match decimal_int64 value with
          | Some retry -> t.retry <- Some retry
          | None -> ())
     | _ -> ());
    None
  end

let feed t fragment =
  if t.closed then invalid_arg "Sse.feed: parser chiuso";
  let events_rev = ref [] in
  let end_line () =
    let line = Buffer.contents t.line in
    Buffer.clear t.line;
    match process_line t line with
    | None -> ()
    | Some event -> events_rev := event :: !events_rev
  in
  String.iter
    (fun character ->
      if t.skip_lf && character = '\n' then
        t.skip_lf <- false
      else begin
        t.skip_lf <- false;
        match character with
        | '\r' ->
            end_line ();
            t.skip_lf <- true
        | '\n' -> end_line ()
        | _ -> Buffer.add_char t.line character
      end)
    fragment;
  List.rev !events_rev

let finish t =
  if t.closed then invalid_arg "Sse.finish: parser già chiuso";
  Buffer.clear t.line;
  reset_event t;
  t.skip_lf <- false;
  t.closed <- true

let snapshot t : snapshot = {
  last_event_id = t.last_event_id;
  retry = t.retry;
}
