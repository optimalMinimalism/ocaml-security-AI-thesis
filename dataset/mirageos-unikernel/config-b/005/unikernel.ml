open Lwt.Infix

module Main
    (Time : Mirage_time.S)
    (Stack : Tcpip.Stack.V4V6)
    (HTTP : Cohttp_lwt.S.Server) = struct

  type outcome = Status of int | Transport of string
  type phase = Queued | Running | Waiting_retry | Succeeded | Failed | Cancelled
  type step = {
    url : string;
    host : Ipaddr.V4.t;
    port : int;
    target : string;
    body : string;
    max_attempts : int;
    retry_delay_ms : int;
    mutable attempts : int;
    mutable outcome : outcome option;
  }
  type job = {
    id : int;
    steps : step array;
    mutable phase : phase;
    mutable current : int option;
    mutable cancel_requested : bool;
    stop : unit Lwt.t;
    stop_u : unit Lwt.u;
  }
  type state = {
    jobs : (int, job) Hashtbl.t;
    queue : job Queue.t;
    limit : int;
    mutable active : int;
    mutable paused : bool;
    mutable next_id : int;
  }

  let phase_name = function
    | Queued -> "queued" | Running -> "running"
    | Waiting_retry -> "waiting_retry" | Succeeded -> "succeeded"
    | Failed -> "failed" | Cancelled -> "cancelled"

  let terminal = function Succeeded | Failed | Cancelled -> true | _ -> false
  let jint n = `Int n
  let optional_int = function None -> `Null | Some n -> jint n
  let outcome_json = function
    | None -> `Null
    | Some (Status n) -> `Assoc ["http_status", jint n]
    | Some (Transport s) -> `Assoc ["transport_error", `String s]

  let job_json j =
    `Assoc [
      "id", jint j.id;
      "state", `String (phase_name j.phase);
      "current_step", optional_int j.current;
      "cancel_requested", `Bool j.cancel_requested;
      "steps", `List (Array.to_list (Array.mapi (fun i s ->
        `Assoc ["index", jint i; "url", `String s.url;
                "attempts", jint s.attempts;
                "max_attempts", jint s.max_attempts;
                "last_outcome", outcome_json s.outcome]) j.steps))
    ]

  exception Invalid of string
  let invalid s = raise (Invalid s)
  let object_fields = function `Assoc xs -> xs | _ -> invalid "Expected a JSON object"
  let field xs k = match List.assoc_opt k xs with
    | Some v -> v | None -> invalid ("Missing field: " ^ k)
  let string = function `String s -> s | _ -> invalid "Expected a string"
  let integer = function `Int n -> n | _ -> invalid "Expected an integer"
  let no_duplicate_fields xs =
    let keys = List.map fst xs in
    if List.length keys <> List.length (List.sort_uniq String.compare keys)
    then invalid "Duplicate JSON fields"

  let parse_step value =
    let xs = object_fields value in
    no_duplicate_fields xs;
    let url = string (field xs "url") in
    let body = string (field xs "body") in
    let max_attempts = integer (field xs "max_attempts") in
    let retry_delay_ms = integer (field xs "retry_delay_ms") in
    if max_attempts <= 0 then invalid "max_attempts must be positive";
    if retry_delay_ms < 0 ||
       Int64.of_int retry_delay_ms > Int64.div Int64.max_int 1_000_000L
    then invalid "retry_delay_ms is outside the supported range";
    if String.exists (fun c -> Char.code c <= 32 || Char.code c = 127) url
    then invalid "URL contains whitespace or control characters";
    let uri = try Uri.of_string url with _ -> invalid "Invalid URL" in
    if Uri.scheme uri <> Some "http" || Uri.userinfo uri <> None ||
       Uri.fragment uri <> None then invalid "Expected an HTTP URL without credentials or fragment";
    let host = match Uri.host uri with
      | Some h -> (match Ipaddr.V4.of_string h with
          | Ok ip -> ip | Error _ -> invalid "Host must be a literal IPv4 address")
      | None -> invalid "Missing host"
    in
    let port = match Uri.port uri with
      | Some p when p > 0 && p <= 65535 -> p
      | _ -> invalid "An explicit valid port is required"
    in
    let path = Uri.path uri in
    if path = "" || path.[0] <> '/' then invalid "An absolute path is required";
    let target = Uri.path_and_query uri in
    { url; host; port; target; body; max_attempts; retry_delay_ms;
      attempts = 0; outcome = None }

  let parse_steps value =
    let xs = object_fields value in
    no_duplicate_fields xs;
    match field xs "steps" with
    | `List (_ :: _ as steps) -> Array.of_list (List.map parse_step steps)
    | _ -> invalid "steps must be a nonempty array"

  (* A direct Mirage TCP HTTP/1.1 client. No DNS, TLS or host networking is
     involved. Responses are drained according to HTTP message framing before
     the attempt completes. Each attempt owns and closes its connection. *)
  module Delivery = struct
    exception Protocol of string
    let protocol s = raise (Protocol s)
    type reader = { flow : Stack.TCP.flow; mutable buffered : string }

    let more r =
      Stack.TCP.read r.flow >>= function
      | Error _ -> Lwt.fail (Protocol "TCP read error")
      | Ok `Eof -> Lwt.return_false
      | Ok (`Data data) ->
          r.buffered <- r.buffered ^ Cstruct.to_string data;
          Lwt.return_true

    let rec line r =
      match String.index_opt r.buffered '\n' with
      | Some i ->
          if i = 0 || r.buffered.[i - 1] <> '\r' then protocol "Invalid HTTP line ending";
          let s = String.sub r.buffered 0 (i - 1) in
          r.buffered <- String.sub r.buffered (i + 1) (String.length r.buffered - i - 1);
          Lwt.return s
      | None ->
          if String.length r.buffered > 65536 then protocol "HTTP line too long";
          more r >>= function
          | false -> Lwt.fail (Protocol "Unexpected EOF in HTTP headers")
          | true -> line r

    let rec discard r n =
      if n = 0L then Lwt.return_unit
      else if r.buffered <> "" then begin
        let used = Int64.to_int (Int64.min n (Int64.of_int (String.length r.buffered))) in
        r.buffered <- String.sub r.buffered used (String.length r.buffered - used);
        discard r (Int64.sub n (Int64.of_int used))
      end else
        more r >>= function
        | false -> Lwt.fail (Protocol "Truncated HTTP body")
        | true -> discard r n

    let rec until_eof r =
      r.buffered <- "";
      more r >>= function false -> Lwt.return_unit | true -> until_eof r

    let rec headers r budget acc =
      line r >>= fun s ->
      let budget = budget - String.length s - 2 in
      if budget < 0 then protocol "Headers too large";
      if s = "" then Lwt.return (List.rev acc)
      else match String.index_opt s ':' with
        | None -> protocol "Malformed HTTP header"
        | Some i ->
            let key = String.lowercase_ascii (String.sub s 0 i) in
            let value = String.trim (String.sub s (i + 1) (String.length s - i - 1)) in
            headers r budget ((key, value) :: acc)

    let rec chunks r =
      line r >>= fun s ->
      let size = List.hd (String.split_on_char ';' s) |> String.trim in
      if size = "" || not (String.for_all (function
          | '0'..'9' | 'a'..'f' | 'A'..'F' -> true | _ -> false) size)
      then protocol "Invalid chunk length";
      let n = try Int64.of_string ("0x" ^ size) with _ -> protocol "Invalid chunk length" in
      if n < 0L then protocol "Invalid chunk length";
      if n = 0L then headers r 65536 [] >|= fun _ -> ()
      else discard r n >>= fun () ->
        line r >>= fun ending ->
        if ending <> "" then protocol "Invalid chunk terminator";
        chunks r

    let content_length values =
      match values with
      | [] -> None
      | first :: rest ->
          if List.exists ((<>) first) rest then protocol "Conflicting Content-Length";
          if first = "" || not (String.for_all (function '0'..'9' -> true | _ -> false) first)
          then protocol "Invalid Content-Length";
          let n = try Int64.of_string first with _ -> protocol "Invalid Content-Length" in
          if n < 0L then protocol "Invalid Content-Length";
          Some n

    let rec response r interim =
      if interim > 32 then protocol "Too many informational responses";
      line r >>= fun status_line ->
      let parts = String.split_on_char ' ' status_line in
      let code = match parts with
        | version :: code :: _ when version = "HTTP/1.1" || version = "HTTP/1.0" ->
            (try
               let n = int_of_string code in
               if String.length code <> 3 || n < 100 || n > 599 then protocol "Invalid status";
               n
             with Failure _ -> protocol "Invalid status")
        | _ -> protocol "Invalid HTTP status line"
      in
      headers r 65536 [] >>= fun hs ->
      if code = 101 then protocol "Protocol upgrade is unsupported"
      else if code < 200 then response r (interim + 1)
      else if code = 204 || code = 304 then Lwt.return code
      else
        let all name = List.filter_map (fun (k,v) -> if k = name then Some v else None) hs in
        let transfer = all "transfer-encoding" in
        let body = match transfer with
          | [] -> (match content_length (all "content-length") with
              | Some n -> discard r n | None -> until_eof r)
          | values ->
              let tokens = String.concat "," values |> String.lowercase_ascii
                |> String.split_on_char ',' |> List.map String.trim in
              if List.rev tokens |> List.hd = "chunked" then chunks r
              else until_eof r
        in
        body >|= fun () -> code

    let post stack s =
      Lwt.catch
        (fun () ->
          Stack.TCP.create_connection (Stack.tcp stack) (Ipaddr.V4 s.host, s.port) >>= function
          | Error _ -> Lwt.return (Transport "TCP connection failed")
          | Ok flow ->
              Lwt.finalize
                (fun () ->
                  let request = Printf.sprintf
                    "POST %s HTTP/1.1\r\nHost: %s:%d\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s"
                    s.target (Ipaddr.V4.to_string s.host) s.port (String.length s.body) s.body in
                  Stack.TCP.write flow (Cstruct.of_string request) >>= function
                  | Error _ -> Lwt.return (Transport "TCP write error")
                  | Ok () -> response {flow; buffered = ""} 0 >|= fun n -> Status n)
                (fun () -> Lwt.catch (fun () -> Stack.TCP.close flow) (fun _ -> Lwt.return_unit)))
        (fun exn -> Lwt.return (Transport (Printexc.to_string exn)))
  end

  (* All state transitions occur synchronously between Lwt suspension points.
     Only pump reserves slots; only finish releases them. Queued tombstones
     are skipped, preserving FIFO order without expensive queue removal. *)
  let rec pump st stack =
    if not st.paused && st.active < st.limit && not (Queue.is_empty st.queue) then begin
      let j = Queue.take st.queue in
      if j.phase = Queued then begin
        st.active <- st.active + 1;
        j.phase <- Running;
        Lwt.async (fun () -> run st stack j 0)
      end;
      pump st stack
    end

  and finish st stack j phase =
    if not (terminal j.phase) then begin
      let held = j.phase <> Queued in
      j.phase <- phase;
      if held then st.active <- st.active - 1;
      pump st stack
    end

  and run st stack j index =
    Lwt.catch
      (fun () ->
        if terminal j.phase then Lwt.return_unit
        else begin
          j.current <- Some index;
          j.phase <- Running;
          let s = j.steps.(index) in
          s.attempts <- s.attempts + 1;
          Delivery.post stack s >>= fun outcome ->
          s.outcome <- Some outcome;
          if j.cancel_requested then begin
            finish st stack j Cancelled;
            Lwt.return_unit
          end else match outcome with
          | Status n when n >= 200 && n < 300 ->
              if index + 1 = Array.length j.steps then begin
                finish st stack j Succeeded;
                Lwt.return_unit
              end else run st stack j (index + 1)
          | _ when s.attempts >= s.max_attempts ->
              finish st stack j Failed;
              Lwt.return_unit
          | _ ->
              j.phase <- Waiting_retry;
              let delay = Int64.mul (Int64.of_int s.retry_delay_ms) 1_000_000L in
              Lwt.pick [Time.sleep_ns delay; Lwt.protected j.stop] >>= fun () ->
              if terminal j.phase then Lwt.return_unit else run st stack j index
        end)
      (fun exn ->
        if not (terminal j.phase) then begin
          (match j.current with
           | Some i -> j.steps.(i).outcome <- Some (Transport (Printexc.to_string exn))
           | None -> ());
          finish st stack j (if j.cancel_requested then Cancelled else Failed)
        end;
        Lwt.return_unit)

  let cancel st stack j =
    match j.phase with
    | Succeeded | Failed | Cancelled -> ()
    | Running -> j.cancel_requested <- true
    | Queued | Waiting_retry ->
        j.cancel_requested <- true;
        if Lwt.is_sleeping j.stop then Lwt.wakeup_later j.stop_u ();
        finish st stack j Cancelled

  let summary st =
    let phases = [Queued; Running; Waiting_retry; Succeeded; Failed; Cancelled] in
    let count phase = Hashtbl.fold (fun _ j n -> if j.phase = phase then n + 1 else n) st.jobs 0 in
    `Assoc ["paused", `Bool st.paused; "concurrency", jint st.limit;
            "active", jint st.active; "total", jint (Hashtbl.length st.jobs);
            "counts", `Assoc (List.map (fun p -> phase_name p, jint (count p)) phases)]

  let respond status json =
    let headers = Cohttp.Header.init_with "content-type" "application/json; charset=utf-8" in
    HTTP.respond_string ~headers ~status ~body:(Yojson.Safe.to_string json) ()

  let error status message = respond status (`Assoc ["error", `String message])

  let read_json body =
    Cohttp_lwt.Body.to_string body >|= fun text ->
    try Yojson.Safe.from_string text with Yojson.Json_error _ -> invalid "Invalid JSON"

  let lookup st text =
    if text = "" || not (String.for_all (function '0'..'9' -> true | _ -> false) text)
    then None
    else match int_of_string_opt text with
      | Some id -> Hashtbl.find_opt st.jobs id
      | None -> None

  let callback st stack _connection request body =
    Lwt.catch
      (fun () ->
        let path = Uri.path (Cohttp.Request.uri request) in
        match Cohttp.Request.meth request, path with
        | `POST, "/jobs" ->
            read_json body >>= fun value ->
            let steps = parse_steps value in
            if st.next_id = max_int then error `Service_unavailable "Identifier space exhausted"
            else begin
              let stop, stop_u = Lwt.wait () in
              let j = {id = st.next_id; steps; phase = Queued; current = None;
                       cancel_requested = false; stop; stop_u} in
              st.next_id <- st.next_id + 1;
              Hashtbl.add st.jobs j.id j;
              Queue.add j st.queue;
              let initial = job_json j in
              pump st stack;
              respond `Accepted initial
            end
        | `POST, "/control" ->
            read_json body >>= fun value ->
            let xs = object_fields value in
            no_duplicate_fields xs;
            let paused = match field xs "paused" with
              | `Bool b -> b | _ -> invalid "paused must be a boolean" in
            st.paused <- paused;
            pump st stack;
            respond `OK (summary st)
        | `GET, "/summary" -> respond `OK (summary st)
        | (`GET | `DELETE as meth), path ->
            (match String.split_on_char '/' path with
             | [""; "jobs"; id] ->
                 (match lookup st id with
                  | None -> error `Not_found "Unknown job"
                  | Some j ->
                      if meth = `DELETE then cancel st stack j;
                      respond `OK (job_json j))
             | _ -> error `Not_found "Unknown endpoint")
        | _ -> error `Bad_request "Unsupported operation")
      (function
        | Invalid message -> error `Bad_request message
        | exn -> error `Internal_server_error (Printexc.to_string exn))

  let start _time stack http =
    let port = Key_gen.port () in
    let limit = Key_gen.concurrency () in
    if limit <= 0 then invalid_arg "concurrency must be positive";
    if port <= 0 || port > 65535 then invalid_arg "port must be between 1 and 65535";
    let st = {jobs = Hashtbl.create 128; queue = Queue.create (); limit;
              active = 0; paused = false; next_id = 1} in
    http (`TCP port) (HTTP.make ~callback:(callback st stack) ())
end
