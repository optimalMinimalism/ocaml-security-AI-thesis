(* OCaml 5.x; only the standard library is required. *)
type request = {
  request_id : int;
  keep_conn : bool;
  params : (string * string) list;
  stdin : string;
}

type partial = {
  request : request;
  params_remainder : string;
  params_terminated : bool;
  stdin_terminated : bool;
}

type event =
  | Complete of request
  | Aborted of partial
  | Request_error of int * string * partial option
  | Incomplete of partial

type connection_error =
  | Invalid_version of { offset : int; version : int }
  | Truncated_record of { offset : int }

type request_state = {
  id : int;
  keep : bool;
  mutable pairs_rev : (string * string) list;
  mutable remainder : string;
  input : Buffer.t;
  mutable params_done : bool;
  mutable stdin_done : bool;
}

type t = {
  requests : (int, request_state) Hashtbl.t;
  ignored : (int, unit) Hashtbl.t;
  mutable pending : string;
  mutable offset : int;
  mutable error : connection_error option;
  mutable finished : bool;
}

let create () = {
  requests = Hashtbl.create 16; ignored = Hashtbl.create 16;
  pending = ""; offset = 0; error = None; finished = false;
}

let byte s i = Char.code s.[i]
let u16 s i = (byte s i lsl 8) lor byte s (i + 1)

let snapshot s = {
  request_id = s.id; keep_conn = s.keep;
  params = List.rev s.pairs_rev; stdin = Buffer.contents s.input;
}

let partial s = {
  request = snapshot s; params_remainder = s.remainder;
  params_terminated = s.params_done; stdin_terminated = s.stdin_done;
}

(* Return None until a complete encoded length is available. Int64 avoids
   overflow when checking a 31-bit length on all supported platforms. *)
let length_at s pos =
  let n = String.length s in
  if pos >= n then None
  else if byte s pos land 0x80 = 0 then Some (Int64.of_int (byte s pos), pos + 1)
  else if n - pos < 4 then None
  else
    let open Int64 in
    let v = logor (shift_left (of_int (byte s pos land 0x7f)) 24)
      (logor (shift_left (of_int (byte s (pos + 1))) 16)
        (logor (shift_left (of_int (byte s (pos + 2))) 8)
          (of_int (byte s (pos + 3))))) in
    Some (v, pos + 4)

let decode_params state chunk =
  let data = state.remainder ^ chunk in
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
          state.pairs_rev <- (name, value) :: state.pairs_rev;
          loop (p2 + nl + vl)
  in
  let consumed = loop 0 in
  state.remainder <- String.sub data consumed (n - consumed)

let process_record t kind id body =
  let fail message =
    let previous = Option.map partial (Hashtbl.find_opt t.requests id) in
    Hashtbl.remove t.requests id;
    Hashtbl.replace t.ignored id ();
    [Request_error (id, message, previous)]
  in
  let complete_if_ready s =
    if s.params_done && s.stdin_done then begin
      Hashtbl.remove t.requests id;
      [Complete (snapshot s)]
    end else []
  in
  if id = 0 then []
  else if kind = 1 then begin
    (* A BEGIN always ends the ignore period, even if it is malformed. *)
    Hashtbl.remove t.ignored id;
    if Hashtbl.mem t.requests id then fail "duplicate BEGIN_REQUEST"
    else if String.length body <> 8 then fail "invalid BEGIN_REQUEST body length"
    else if u16 body 0 <> 1 then fail "unsupported role"
    else begin
      Hashtbl.add t.requests id {
        id; keep = byte body 2 land 1 <> 0; pairs_rev = [];
        remainder = ""; input = Buffer.create 128;
        params_done = false; stdin_done = false;
      };
      []
    end
  end else if kind <> 2 && kind <> 4 && kind <> 5 then []
  else if Hashtbl.mem t.ignored id then []
  else match Hashtbl.find_opt t.requests id with
    | None -> fail "record without BEGIN_REQUEST"
    | Some s ->
      if kind = 2 then
        if String.length body <> 0 then fail "invalid ABORT_REQUEST body length"
        else begin
          let p = partial s in
          Hashtbl.remove t.requests id;
          [Aborted p]
        end
      else if kind = 4 then
        if s.params_done then fail "PARAMS after termination"
        else if body = "" then begin
          s.params_done <- true;
          if s.remainder <> "" then fail "incomplete PARAMS pair at termination"
          else complete_if_ready s
        end else begin
          decode_params s body;
          []
        end
      else if s.stdin_done then fail "STDIN after termination"
      else if body = "" then begin
        s.stdin_done <- true;
        complete_if_ready s
      end else begin
        Buffer.add_string s.input body;
        []
      end

let feed t fragment =
  if t.finished then ([], t.error)
  else match t.error with
    | Some e -> ([], Some e)
    | None ->
      t.pending <- t.pending ^ fragment;
      let events_rev = ref [] in
      let rec parse () =
        let n = String.length t.pending in
        if n > 0 && byte t.pending 0 <> 1 then begin
          let e = Invalid_version { offset = t.offset; version = byte t.pending 0 } in
          t.error <- Some e
        end else if n >= 8 then begin
          let content_length = u16 t.pending 4 in
          let padding_length = byte t.pending 6 in
          let total = 8 + content_length + padding_length in
          if n >= total then begin
            let kind = byte t.pending 1 in
            let id = u16 t.pending 2 in
            let body = String.sub t.pending 8 content_length in
            t.pending <- String.sub t.pending total (n - total);
            t.offset <- t.offset + total;
            let events = process_record t kind id body in
            events_rev := List.rev_append events !events_rev;
            parse ()
          end
        end
      in
      parse ();
      (List.rev !events_rev, t.error)

let finish t =
  if t.finished then ([], t.error)
  else begin
    t.finished <- true;
    let states = Hashtbl.fold (fun _ s acc -> s :: acc) t.requests [] in
    let states = List.sort (fun a b -> Int.compare a.id b.id) states in
    let events = List.map (fun s -> Incomplete (partial s)) states in
    Hashtbl.clear t.requests;
    (match t.error with
     | Some _ -> ()
     | None when t.pending <> "" ->
       t.error <- Some (Truncated_record { offset = t.offset })
     | None -> ());
    (events, t.error)
  end
