open Lwt.Infix

module Main (Stack : Mirage_stack.V4V6) = struct
  module Tcp = Stack.TCP
  module String_set = Set.Make (String)

  type client = {
    flow : Tcp.flow;
    mutable topics : String_set.t;
    mutable tail : unit Lwt.t;
    mutable closed : bool;
  }

  let clients = ref []
  let retained = Hashtbl.create 32

  (* All state changes and queue insertions occur without yielding. *)
  let enqueue client line =
    if not client.closed then begin
      let previous = client.tail in
      client.tail <-
        previous >>= fun () ->
        if client.closed then Lwt.return_unit
        else
          Lwt.catch
            (fun () ->
              Tcp.write client.flow (Cstruct.of_string (line ^ "\n")) >>= function
              | Ok () -> Lwt.return_unit
              | Error _ -> client.closed <- true; Tcp.close client.flow)
            (fun _ -> client.closed <- true; Lwt.catch (fun () -> Tcp.close client.flow) (fun _ -> Lwt.return_unit))
    end

  let valid_topic s =
    String.length s > 0 &&
    String.for_all (function
      | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '.' -> true
      | _ -> false) s

  let after_prefix prefix line =
    let n = String.length prefix in
    if String.length line >= n && String.sub line 0 n = prefix then
      Some (String.sub line n (String.length line - n))
    else None

  let command client line =
    match after_prefix "SUB " line with
    | Some topic when valid_topic topic ->
        let fresh = not (String_set.mem topic client.topics) in
        client.topics <- String_set.add topic client.topics;
        enqueue client "OK";
        if fresh then Option.iter (fun text -> enqueue client ("MESSAGE " ^ topic ^ " " ^ text)) (Hashtbl.find_opt retained topic)
    | _ ->
      match after_prefix "UNSUB " line with
      | Some topic when valid_topic topic ->
          client.topics <- String_set.remove topic client.topics;
          enqueue client "OK"
      | _ ->
        match after_prefix "PUB " line with
        | Some rest ->
            (match String.index_opt rest ' ' with
             | Some i ->
                 let topic = String.sub rest 0 i in
                 let text = String.sub rest (i + 1) (String.length rest - i - 1) in
                 if valid_topic topic then begin
                   Hashtbl.replace retained topic text;
                   enqueue client "OK";
                   List.iter (fun recipient ->
                     if not recipient.closed && String_set.mem topic recipient.topics then
                       enqueue recipient ("MESSAGE " ^ topic ^ " " ^ text)) !clients
                 end else enqueue client "ERROR comando"
             | None -> enqueue client "ERROR comando")
        | None when line = "LIST" ->
            let topics = Hashtbl.fold (fun topic _ acc -> topic :: acc) retained [] |> List.sort String.compare in
            enqueue client (match topics with [] -> "TOPICS" | _ -> "TOPICS " ^ String.concat " " topics)
        | None -> enqueue client "ERROR comando"

  let serve flow =
    let client = { flow; topics = String_set.empty; tail = Lwt.return_unit; closed = false } in
    clients := client :: !clients;
    let pending = Buffer.create 256 in
    let rec read () =
      if client.closed then Lwt.return_unit else
      Tcp.read flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) ->
          let chunk = Cstruct.to_string data in
          String.iter (fun c ->
            if c = '\n' then begin
              let line = Buffer.contents pending in
              Buffer.clear pending;
              command client line
            end else Buffer.add_char pending c) chunk;
          read ()
    in
    Lwt.finalize
      (fun () -> Lwt.catch read (fun _ -> Lwt.return_unit))
      (fun () ->
        client.closed <- true;
        client.topics <- String_set.empty;
        clients := List.filter (fun c -> c != client) !clients;
        Lwt.catch (fun () -> Tcp.close flow) (fun _ -> Lwt.return_unit))

  let start stack =
    Tcp.listen (Stack.tcp stack) ~port:7002 serve;
    Stack.listen stack
end
