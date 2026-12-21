type request_data = {
  request_id : int;
  keep_conn : bool;
  params : (string * string) list;
  stdin : string;
}

type partial_data = {
  request : request_data;
  params_remaining : string;
  params_ended : bool;
  stdin_ended : bool;
}

type request_error = {
  request_id : int;
  reason : string;
  partial : partial_data option;
}

type event =
  | Complete of request_data
  | Aborted of partial_data
  | Request_error of request_error
  | Incomplete of partial_data

type connection_error = {
  offset : int64;
  reason : string;
}

type request_state = {
  id : int;
  keep : bool;
  mutable params_rev : (string * string) list;
  mutable pending : string;
  input : Buffer.t;
  mutable params_done : bool;
  mutable stdin_done : bool;
}

type physical = {
  start : int64;
  kind : int;
  id : int;
  content_length : int;
  padding_length : int;
  content : Buffer.t;
  mutable content_left : int;
  mutable padding_left : int;
}

type t = {
  requests : (int, request_state) Hashtbl.t;
  ignored : (int, unit) Hashtbl.t;
  header : Buffer.t;
  mutable record : physical option;
  mutable offset : int64;
  mutable failure : connection_error option;
  mutable finished : bool;
}

let create () = {
  requests = Hashtbl.create 16;
  ignored = Hashtbl.create 16;
  header = Buffer.create 8;
  record = None;
  offset = 0L;
  failure = None;
  finished = false;
}

let snapshot s = {
  request_id = s.id;
  keep_conn = s.keep;
  params = List.rev s.params_rev;
  stdin = Buffer.contents s.input;
}

let partial s = {
  request = snapshot s;
  params_remaining = s.pending;
  params_ended = s.params_done;
  stdin_ended = s.stdin_done;
}

let byte s i = Char.code s.[i]
let u16 s i = (byte s i lsl 8) lor byte s (i + 1)

(* Lengths are held as int64 until checked against the available bytes. *)
let length_at s pos =
  let n = String.length s in
  if pos >= n then None
  else if byte s pos land 128 = 0 then
    Some (Int64.of_int (byte s pos), pos + 1)
  else if n - pos < 4 then None
  else
    let open Int64 in
    let v = logor (shift_left (of_int (byte s pos land 127)) 24)
      (logor (shift_left (of_int (byte s (pos + 1))) 16)
        (logor (shift_left (of_int (byte s (pos + 2))) 8)
          (of_int (byte s (pos + 3))))) in
    Some (v, pos + 4)

let decode_params s =
  let data = s.pending in
  let n = String.length data in
  let rec loop pos =
    match length_at data pos with
    | None -> pos
    | Some (name_len, p1) ->
      match length_at data p1 with
      | None -> pos
      | Some (value_len, p2) ->
        let available = Int64.of_int (n - p2) in
        if Int64.add name_len value_len > available then pos
        else
          let nl = Int64.to_int name_len and vl = Int64.to_int value_len in
          let name = String.sub data p2 nl in
          let value = String.sub data (p2 + nl) vl in
          s.params_rev <- (name, value) :: s.params_rev;
          loop (p2 + nl + vl)
  in
  let consumed = loop 0 in
  s.pending <- String.sub data consumed (n - consumed)

let process t kind id body =
  if id = 0 || (kind <> 1 && kind <> 2 && kind <> 4 && kind <> 5) then []
  else
    let existing = Hashtbl.find_opt t.requests id in
    let fail reason =
      let p = Option.map partial existing in
      Hashtbl.remove t.requests id;
      Hashtbl.replace t.ignored id ();
      [Request_error { request_id = id; reason; partial = p }]
    in
    if kind = 1 then begin
      (* A BEGIN clears the suppression from an earlier request error. *)
      Hashtbl.remove t.ignored id;
      match existing with
      | Some _ -> fail "BEGIN_REQUEST duplicato"
      | None ->
        if String.length body <> 8 then fail "lunghezza BEGIN_REQUEST non valida"
        else if u16 body 0 <> 1 then fail "ruolo diverso da Responder"
        else begin
          Hashtbl.replace t.requests id {
            id; keep = byte body 2 land 1 <> 0;
            params_rev = []; pending = ""; input = Buffer.create 128;
            params_done = false; stdin_done = false;
          };
          []
        end
    end else if Hashtbl.mem t.ignored id then []
    else match existing with
    | None -> fail "record supportato senza BEGIN_REQUEST"
    | Some s ->
      if kind = 2 then
        if String.length body <> 0 then fail "lunghezza ABORT_REQUEST non valida"
        else begin
          Hashtbl.remove t.requests id;
          [Aborted (partial s)]
        end
      else begin
        let err =
          if kind = 4 then
            if s.params_done then Some "PARAMS dopo la terminazione"
            else if body = "" then begin
              s.params_done <- true;
              if s.pending <> "" then Some "terminatore PARAMS con coppia incompleta" else None
            end else begin
              s.pending <- s.pending ^ body;
              decode_params s;
              None
            end
          else if s.stdin_done then Some "STDIN dopo la terminazione"
          else if body = "" then (s.stdin_done <- true; None)
          else (Buffer.add_string s.input body; None)
        in
        match err with
        | Some reason -> fail reason
        | None when s.params_done && s.stdin_done ->
          Hashtbl.remove t.requests id;
          [Complete (snapshot s)]
        | None -> []
      end

let feed t fragment =
  if t.finished then ([], t.failure)
  else match t.failure with
  | Some e -> ([], Some e)
  | None ->
    let events = ref [] in
    let length = String.length fragment in
    let pos = ref 0 in
    let advance count =
      pos := !pos + count;
      t.offset <- Int64.add t.offset (Int64.of_int count)
    in
    let add_events xs = List.iter (fun e -> events := e :: !events) xs in
    while !pos < length && t.failure = None do
      match t.record with
      | None ->
        let need = 8 - Buffer.length t.header in
        let count = min need (length - !pos) in
        Buffer.add_substring t.header fragment !pos count;
        advance count;
        if Buffer.length t.header = 8 then begin
          let h = Buffer.contents t.header in
          Buffer.clear t.header;
          let start = Int64.sub t.offset 8L in
          if byte h 0 <> 1 then
            t.failure <- Some { offset = start; reason = "versione FastCGI diversa da 1" }
          else begin
            let content_length = u16 h 4 and padding_length = byte h 6 in
            let r = {
              start; kind = byte h 1; id = u16 h 2;
              content_length; padding_length;
              content = Buffer.create content_length;
              content_left = content_length; padding_left = padding_length;
            } in
            if content_length = 0 && padding_length = 0 then
              add_events (process t r.kind r.id "")
            else t.record <- Some r
          end
        end
      | Some r ->
        if r.content_left > 0 then begin
          let count = min r.content_left (length - !pos) in
          Buffer.add_substring r.content fragment !pos count;
          r.content_left <- r.content_left - count;
          advance count
        end else begin
          let count = min r.padding_left (length - !pos) in
          r.padding_left <- r.padding_left - count;
          advance count
        end;
        if r.content_left = 0 && r.padding_left = 0 then begin
          t.record <- None;
          add_events (process t r.kind r.id (Buffer.contents r.content))
        end
    done;
    (List.rev !events, t.failure)

let finish t =
  if t.finished then ([], t.failure)
  else begin
    t.finished <- true;
    let error = match t.failure with
      | Some e -> Some e
      | None ->
        match t.record with
        | Some r -> Some { offset = r.start; reason = "record FastCGI troncato" }
        | None when Buffer.length t.header > 0 ->
          Some { offset = Int64.sub t.offset (Int64.of_int (Buffer.length t.header));
                 reason = "intestazione FastCGI troncata" }
        | None -> None
    in
    t.failure <- error;
    let states = Hashtbl.fold (fun _ s acc -> s :: acc) t.requests [] in
    let states = List.sort (fun a b -> compare a.id b.id) states in
    Hashtbl.clear t.requests;
    (List.map (fun s -> Incomplete (partial s)) states, error)
  end
