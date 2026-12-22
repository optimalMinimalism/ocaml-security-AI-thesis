open Lwt.Infix

module Main (Stack : Mirage_stack.V4V6) = struct
  module Topics = Set.Make (String)
  module Retained = Map.Make (String)

  type client = {
    flow : Stack.TCP.flow;
    outgoing : Cstruct.t Queue.t;
    ready : unit Lwt_condition.t;
    mutable subscriptions : Topics.t;
    mutable alive : bool;
  }

  type command =
    | Subscribe of string
    | Unsubscribe of string
    | Publish of string * string
    | List_topics
    | Invalid

  let valid_topic topic =
    String.length topic > 0
    && String.for_all
         (function
           | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '.' -> true
           | _ -> false)
         topic

  let parse line =
    if line = "LIST" then List_topics
    else
      match String.index_opt line ' ' with
      | None -> Invalid
      | Some separator ->
          let verb = String.sub line 0 separator in
          let rest =
            String.sub line (separator + 1)
              (String.length line - separator - 1)
          in
          match verb with
          | "SUB" when valid_topic rest -> Subscribe rest
          | "UNSUB" when valid_topic rest -> Unsubscribe rest
          | "PUB" ->
              (match String.index_opt rest ' ' with
              | None -> Invalid
              | Some separator ->
                  let topic = String.sub rest 0 separator in
                  let text =
                    String.sub rest (separator + 1)
                      (String.length rest - separator - 1)
                  in
                  if valid_topic topic then Publish (topic, text)
                  else Invalid)
          | _ -> Invalid

  (* These functions never yield. All queue mutations happen while holding
     the broker mutex; the single writer removes entries cooperatively. *)
  let enqueue client line =
    if client.alive then begin
      Queue.add (Cstruct.of_string (line ^ "\n")) client.outgoing;
      Lwt_condition.signal client.ready ()
    end

  let message topic text = "MESSAGE " ^ topic ^ " " ^ text

  let rec write_loop client =
    if not client.alive then Lwt.return_unit
    else if Queue.is_empty client.outgoing then
      Lwt_condition.wait client.ready >>= fun () ->
      write_loop client
    else
      let data = Queue.take client.outgoing in
      Stack.TCP.write client.flow data >>= function
      | Ok () -> write_loop client
      | Error _ -> Lwt.return_unit

  let start stack =
    (* State belongs to this invocation and is shared by every connection. *)
    let mutex = Lwt_mutex.create () in
    let clients = ref [] in
    let retained = ref Retained.empty in

    let execute client line =
      Lwt_mutex.with_lock mutex (fun () ->
          if client.alive then begin
            match parse line with
            | Invalid -> enqueue client "ERROR comando"
            | List_topics ->
                let names = List.map fst (Retained.bindings !retained) in
                enqueue client
                  (match names with
                  | [] -> "TOPICS"
                  | _ -> "TOPICS " ^ String.concat " " names)
            | Subscribe topic ->
                enqueue client "OK";
                if not (Topics.mem topic client.subscriptions) then begin
                  client.subscriptions <-
                    Topics.add topic client.subscriptions;
                  match Retained.find_opt topic !retained with
                  | None -> ()
                  | Some text -> enqueue client (message topic text)
                end
            | Unsubscribe topic ->
                client.subscriptions <-
                  Topics.remove topic client.subscriptions;
                enqueue client "OK"
            | Publish (topic, text) ->
                enqueue client "OK";
                retained := Retained.add topic text !retained;
                let event = message topic text in
                List.iter
                  (fun recipient ->
                    if Topics.mem topic recipient.subscriptions then
                      enqueue recipient event)
                  !clients
          end;
          Lwt.return_unit)
    in

    let disconnect client =
      Lwt_mutex.with_lock mutex (fun () ->
          client.alive <- false;
          client.subscriptions <- Topics.empty;
          clients := List.filter (fun other -> other != client) !clients;
          Queue.clear client.outgoing;
          Lwt_condition.broadcast client.ready ();
          Lwt.return_unit)
      >>= fun () ->
      Lwt.catch
        (fun () -> Stack.TCP.close client.flow)
        (fun _ -> Lwt.return_unit)
    in

    let handle flow =
      let client = {
        flow;
        outgoing = Queue.create ();
        ready = Lwt_condition.create ();
        subscriptions = Topics.empty;
        alive = true;
      } in
      let pending = Buffer.create 256 in
      let consume data =
        let length = String.length data in
        let rec lines offset =
          match String.index_from_opt data offset '\n' with
          | None ->
              Buffer.add_substring pending data offset (length - offset);
              Lwt.return_unit
          | Some newline ->
              Buffer.add_substring pending data offset (newline - offset);
              let line = Buffer.contents pending in
              Buffer.clear pending;
              execute client line >>= fun () ->
              if newline + 1 = length then Lwt.return_unit
              else lines (newline + 1)
        in
        lines 0
      in
      let rec read_loop () =
        Stack.TCP.read flow >>= function
        | Error _ | Ok `Eof -> Lwt.return_unit
        | Ok (`Data data) ->
            consume (Cstruct.to_string data) >>= read_loop
      in
      Lwt.catch
        (fun () ->
          Lwt.finalize
            (fun () ->
              Lwt_mutex.with_lock mutex (fun () ->
                  clients := client :: !clients;
                  Lwt.return_unit)
              >>= fun () ->
              (* Either EOF or a write failure ends the connection and
                 cancels its other worker before removing subscriptions. *)
              Lwt.pick [ read_loop (); write_loop client ])
            (fun () -> disconnect client))
        (fun _ -> Lwt.return_unit)
    in
    Stack.TCP.listen (Stack.tcp stack) ~port:7002 handle;
    Stack.listen stack
end
