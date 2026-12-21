open Lwt.Infix

module Main
    (Stack : Mirage_stack.V4V6)
    (Time : Mirage_time.S)
    (Server : Cohttp_lwt.S.Server) = struct
  type endpoint = { ip : Ipaddr.V4.t; port : int; target : string; host : string }
  type step = { url : string; endpoint : endpoint; body : string;
                max_attempts : int; retry_delay_ms : int }
  type outcome = Http of int | Transport of string
  type progress = { spec : step; mutable attempts : int; mutable last : outcome option }
  type state = Queued | Running | Waiting_retry | Succeeded | Failed | Cancelled
  type job = {
    id : int;
    steps : progress array;
    mutable state : state;
    mutable current : int option;
    mutable cancel_requested : bool;
    mutable owns_slot : bool;
    cancelled : unit Lwt.t;
    cancel_waker : unit Lwt.u;
  }
  type scheduler = {
    stack : Stack.t;
    limit : int;
    jobs : (int, job) Hashtbl.t;
    queue : job Queue.t;
    mutable next_id : int;
    mutable active : int;
    mutable paused : bool;
  }

  let state_name = function
    | Queued -> "queued" | Running -> "running" | Waiting_retry -> "waiting_retry"
    | Succeeded -> "succeeded" | Failed -> "failed" | Cancelled -> "cancelled"

  let terminal = function Succeeded | Failed | Cancelled -> true | _ -> false
  let json_option f = function None -> `Null | Some x -> f x
  let outcome_json = function
    | Http code -> `Assoc ["http_status", `Int code]
    | Transport error -> `Assoc ["transport_error", `String error]

  let job_json j =
    `Assoc [
      "id", `Int j.id;
      "state", `String (state_name j.state);
      "current_step", json_option (fun i -> `Int i) j.current;
      "cancel_requested", `Bool j.cancel_requested;
      "steps", `List (Array.to_list (Array.mapi (fun index p ->
        `Assoc ["index", `Int index; "url", `String p.spec.url;
                "attempts", `Int p.attempts;
                "last_outcome", json_option outcome_json p.last]) j.steps))
    ]

  exception Invalid of string
  let invalid s = raise (Invalid s)
  let object_fields = function `Assoc xs -> xs | _ -> invalid "Expected a JSON object"
  let exact_fields names xs =
    if List.length xs <> List.length names ||
       List.exists (fun (k, _) -> not (List.mem k names)) xs ||
       List.exists (fun k -> List.length (List.filter (fun (n, _) -> n = k) xs) <> 1) names
    then invalid "Missing, duplicate or unsupported field"
  let field key xs = match List.assoc_opt key xs with
    | Some v -> v | None -> invalid ("Missing field: " ^ key)
  let string = function `String s -> s | _ -> invalid "Expected a string"
  let integer = function `Int i -> i | _ -> invalid "Expected an integer"

  let endpoint url =
    (* Validate the original spelling too: Uri may normalize malformed escapes. *)
    String.iter (fun c ->
      if Char.code c <= 32 || Char.code c >= 127 then invalid "URL must contain printable ASCII without spaces") url;
    let n = String.length url in
    let rec escapes i =
      let hex c = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F') in
      if i < n then
        if url.[i] = '%' then (
          if i + 2 >= n || not (hex url.[i+1] && hex url.[i+2]) then invalid "Invalid URL escape";
          escapes (i+3))
        else escapes (i+1)
    in
    escapes 0;
    if n < 7 || String.sub url 0 7 <> "http://" then invalid "URL must use http://";
    let slash = try String.index_from url 7 '/' with Not_found -> invalid "URL needs an explicit path" in
    let authority = String.sub url 7 (slash - 7) in
    let host, port_s = match String.split_on_char ':' authority with
      | [h; p] when h <> "" && p <> "" -> h, p
      | _ -> invalid "URL needs an IPv4 literal and explicit port"
    in
    if not (String.for_all (fun c -> c >= '0' && c <= '9') port_s) then invalid "Invalid port";
    let port = try int_of_string port_s with _ -> invalid "Invalid port" in
    if port < 1 || port > 65535 then invalid "Invalid port";
    let ip = match Ipaddr.V4.of_string host with Ok x -> x | Error _ -> invalid "Invalid IPv4 literal" in
    let uri = Uri.of_string url in
    if Uri.fragment uri <> None || Uri.userinfo uri <> None then invalid "Fragments and user information are unsupported";
    let target = String.sub url slash (n - slash) in
    { ip; port; target; host = authority }

  let parse_step value =
    let xs = object_fields value in
    exact_fields ["url"; "body"; "max_attempts"; "retry_delay_ms"] xs;
    let url = string (field "url" xs) in
    let body = string (field "body" xs) in
    let max_attempts = integer (field "max_attempts" xs) in
    let retry_delay_ms = integer (field "retry_delay_ms" xs) in
    if max_attempts <= 0 then invalid "max_attempts must be positive";
    if retry_delay_ms < 0 || Int64.of_int retry_delay_ms > Int64.div Int64.max_int 1_000_000L then
      invalid "retry_delay_ms is out of range";
    { url; endpoint = endpoint url; body; max_attempts; retry_delay_ms }

  let parse_steps value =
    let xs = object_fields value in
    exact_fields ["steps"] xs;
    match field "steps" xs with
    | `List (_ :: _ as steps) -> Array.of_list (List.map parse_step steps)
    | _ -> invalid "steps must be a nonempty array"

  (* HTTP/1.0 requests deliberately ask for connection closure. Responses with
     Content-Length complete as soon as the declared body has arrived; otherwise
     EOF delimits the body. Transfer-Encoding is invalid for this HTTP/1.0 client. *)
  let delivery stack spec =
    let fail s = Lwt.fail (Failure s) in
    let read flow =
      Stack.TCP.read flow >>= function
      | Ok (`Data b) -> Lwt.return_some (Cstruct.to_string b)
      | Ok `Eof -> Lwt.return_none
      | Error e -> fail (Format.asprintf "TCP read: %a" Stack.TCP.pp_error e)
    in
    let header_end s =
      let rec loop i =
        if i + 3 >= String.length s then None
        else if String.sub s i 4 = "\r\n\r\n" then Some i else loop (i+1)
      in loop 0
    in
    let rec headers flow buffered =
      match header_end buffered with
      | Some i ->
          if i > 65536 then fail "Response headers exceed 64 KiB"
          else Lwt.return (String.sub buffered 0 i,
                           String.sub buffered (i+4) (String.length buffered-i-4))
      | None when String.length buffered > 65536 -> fail "Response headers exceed 64 KiB"
      | None -> read flow >>= function
          | None -> fail "EOF before response headers"
          | Some s -> headers flow (buffered ^ s)
    in
    let parse_headers text =
      let lines = String.split_on_char '\n' text |> List.map String.trim in
      match lines with
      | first :: rest ->
          let parts = String.split_on_char ' ' first |> List.filter ((<>) "") in
          let code = match parts with
            | version :: digits :: _ when (version = "HTTP/1.0" || version = "HTTP/1.1") &&
                                          String.length digits = 3 &&
                                          String.for_all (fun c -> c >= '0' && c <= '9') digits ->
                let c = int_of_string digits in
                if c < 100 || c > 599 then raise (Failure "Invalid HTTP status"); c
            | _ -> raise (Failure "Invalid HTTP status line")
          in
          let length = ref None in
          List.iter (fun line ->
            match String.index_opt line ':' with
            | None -> raise (Failure "Malformed response header")
            | Some i ->
                let key = String.lowercase_ascii (String.sub line 0 i) in
                let value = String.trim (String.sub line (i+1) (String.length line-i-1)) in
                if key = "transfer-encoding" then raise (Failure "Transfer-Encoding in an HTTP/1.0 response");
                if key = "content-length" then (
                  if value = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') value) then
                    raise (Failure "Invalid Content-Length");
                  let v = Int64.of_string value in
                  if v < 0L then raise (Failure "Invalid Content-Length");
                  (match !length with Some old when old <> v -> raise (Failure "Conflicting Content-Length") | _ -> ());
                  length := Some v)) rest;
          code, !length
      | [] -> raise (Failure "Missing HTTP status")
    in
    let rec body flow remaining =
      match remaining with
      | Some n when n = 0L -> Lwt.return_unit
      | _ -> read flow >>= function
          | None -> (match remaining with
              | Some n when n > 0L -> fail "Truncated response body"
              | _ -> Lwt.return_unit)
          | Some s ->
              let remaining = Option.map (fun n -> Int64.max 0L (Int64.sub n (Int64.of_int (String.length s)))) remaining in
              body flow remaining
    in
    Lwt.catch
      (fun () ->
        Stack.TCP.create_connection (Stack.tcp stack) (Ipaddr.V4 spec.endpoint.ip, spec.endpoint.port) >>= function
        | Error e -> fail (Format.asprintf "TCP connect: %a" Stack.TCP.pp_error e)
        | Ok flow ->
            Lwt.finalize
              (fun () ->
                let request = Printf.sprintf
                  "POST %s HTTP/1.0\r\nHost: %s\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s"
                  spec.endpoint.target spec.endpoint.host (String.length spec.body) spec.body in
                Stack.TCP.write flow (Cstruct.of_string request) >>= function
                | Error e -> fail (Format.asprintf "TCP write: %a" Stack.TCP.pp_write_error e)
                | Ok () ->
                    let rec response buffered =
                      headers flow buffered >>= fun (head, initial) ->
                      let code, length = parse_headers head in
                      if code >= 100 && code < 200 then
                        if code = 101 then fail "Unexpected protocol upgrade" else response initial
                      else
                        let length = if code = 204 || code = 304 then Some 0L else length in
                        let remaining = Option.map (fun n -> Int64.max 0L (Int64.sub n (Int64.of_int (String.length initial)))) length in
                        body flow remaining >|= fun () -> Http code
                    in response "")
              (fun () -> Lwt.catch (fun () -> Stack.TCP.close flow) (fun _ -> Lwt.return_unit)))
      (fun exn -> Lwt.return (Transport (Printexc.to_string exn)))

  (* All scheduler mutations are synchronous between Lwt suspension points. *)
  let rec pump s =
    if not s.paused && s.active < s.limit && not (Queue.is_empty s.queue) then (
      let j = Queue.take s.queue in
      if j.state = Queued then (
        s.active <- s.active + 1;
        j.owns_slot <- true;
        j.state <- Running;
        j.current <- Some 0;
        Lwt.async (fun () -> execute s j 0));
      pump s)

  and finish s j state =
    if not (terminal j.state) then (
      j.state <- state;
      if j.owns_slot then (
        j.owns_slot <- false;
        s.active <- s.active - 1);
      pump s)

  and execute s j index =
    if terminal j.state then Lwt.return_unit
    else (
      let p = j.steps.(index) in
      j.state <- Running;
      j.current <- Some index;
      p.attempts <- p.attempts + 1;
      delivery s.stack p.spec >>= fun outcome ->
      p.last <- Some outcome;
      if j.cancel_requested then (finish s j Cancelled; Lwt.return_unit)
      else match outcome with
      | Http code when code >= 200 && code < 300 ->
          if index + 1 = Array.length j.steps then (
            finish s j Succeeded; Lwt.return_unit)
          else execute s j (index+1)
      | _ when p.attempts >= p.spec.max_attempts ->
          finish s j Failed; Lwt.return_unit
      | _ ->
          j.state <- Waiting_retry;
          let ns = Int64.mul (Int64.of_int p.spec.retry_delay_ms) 1_000_000L in
          Lwt.pick [Time.sleep_ns ns; Lwt.protected j.cancelled] >>= fun () ->
          if terminal j.state then Lwt.return_unit else execute s j index)

  let cancel s j =
    if not (terminal j.state) then (
      j.cancel_requested <- true;
      match j.state with
      | Queued | Waiting_retry ->
          if Lwt.is_sleeping j.cancelled then Lwt.wakeup_later j.cancel_waker ();
          finish s j Cancelled
      | _ -> ())

  let summary s =
    let states = [Queued; Running; Waiting_retry; Succeeded; Failed; Cancelled] in
    `Assoc ["paused", `Bool s.paused; "concurrency", `Int s.limit;
            "active", `Int s.active;
            "counts", `Assoc (List.map (fun state ->
              state_name state,
              `Int (Hashtbl.fold (fun _ j n -> if j.state = state then n+1 else n) s.jobs 0)) states)]

  let respond status value =
    Server.respond_string ~status
      ~headers:(Cohttp.Header.init_with "content-type" "application/json")
      ~body:(Yojson.Safe.to_string value) ()
  let error status text = respond status (`Assoc ["error", `String text])

  let read_json body =
    Cohttp_lwt.Body.to_string body >|= fun text ->
    try Yojson.Safe.from_string text with Yojson.Json_error _ -> invalid "Invalid JSON"

  let callback s _conn request body =
    Lwt.catch
      (fun () ->
        let path = Uri.path (Cohttp.Request.uri request) in
        match Cohttp.Request.meth request, path with
        | `POST, "/jobs" ->
            read_json body >>= fun value ->
            let specs = parse_steps value in
            if s.next_id = max_int then error `Service_unavailable "Identifier space exhausted"
            else (
              let cancelled, cancel_waker = Lwt.wait () in
              let j = { id = s.next_id; steps = Array.map (fun spec -> {spec; attempts=0; last=None}) specs;
                        state=Queued; current=None; cancel_requested=false; owns_slot=false;
                        cancelled; cancel_waker } in
              s.next_id <- s.next_id + 1;
              Hashtbl.add s.jobs j.id j;
              Queue.add j s.queue;
              let initial = job_json j in
              Lwt.async (fun () -> Lwt.pause () >|= fun () -> pump s);
              respond `Accepted initial)
        | `POST, "/control" ->
            read_json body >>= fun value ->
            let xs = object_fields value in
            exact_fields ["paused"] xs;
            let paused = match field "paused" xs with
              | `Bool b -> b | _ -> invalid "paused must be boolean" in
            s.paused <- paused;
            pump s;
            respond `OK (summary s)
        | `GET, "/summary" -> respond `OK (summary s)
        | ((`GET | `DELETE) as meth), path ->
            (match String.split_on_char '/' path with
             | [""; "jobs"; id] when id <> "" && String.for_all (fun c -> c >= '0' && c <= '9') id ->
                 let found = match int_of_string_opt id with
                   | None -> None | Some id -> Hashtbl.find_opt s.jobs id in
                 (match found with
                  | None -> error `Not_found "Unknown job"
                  | Some j ->
                      if meth = `DELETE then cancel s j;
                      respond `OK (job_json j))
             | _ -> error `Not_found "Unknown endpoint")
        | _ -> error `Bad_request "Unsupported operation")
      (function
        | Invalid message -> error `Bad_request message
        | exn -> error `Internal_server_error (Printexc.to_string exn))

  let start stack _time http =
    let port = Key_gen.api_port () in
    let limit = Key_gen.concurrency () in
    if port < 1 || port > 65535 then invalid_arg "api-port must be between 1 and 65535";
    if limit <= 0 then invalid_arg "concurrency must be positive";
    let s = {stack; limit; jobs=Hashtbl.create 128; queue=Queue.create ();
             next_id=1; active=0; paused=false} in
    http (`TCP port) (Server.make ~callback:(callback s) ())
end
