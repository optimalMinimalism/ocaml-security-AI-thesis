open Lwt.Infix

module Main (Stack : Mirage_stack.V4V6) = struct
  module Tcp = Stack.TCP
  module String_set = Set.Make (String)

  type client = {
    flow : Tcp.flow;
    outgoing : string Lwt_stream.t;
    push : string option -> unit;
    mutable subscriptions : String_set.t;
    mutable active : bool;
  }

  type broker = {
    retained : (string, string) Hashtbl.t;
    subscribers : (string, client list) Hashtbl.t;
  }

  let valid_topic topic =
    String.length topic > 0
    && String.for_all
         (function
           | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '-' | '.' -> true
           | _ -> false)
         topic

  type command = Sub of string | Unsub of string | Pub of string * string | List

  let parse line =
    if line = "LIST" then Some List
    else if String.starts_with ~prefix:"SUB " line then
      let topic = String.sub line 4 (String.length line - 4) in
      if valid_topic topic then Some (Sub topic) else None
    else if String.starts_with ~prefix:"UNSUB " line then
      let topic = String.sub line 6 (String.length line - 6) in
      if valid_topic topic then Some (Unsub topic) else None
    else if String.starts_with ~prefix:"PUB " line then
      match String.index_from_opt line 4 ' ' with
      | None -> None
      | Some separator ->
          let topic = String.sub line 4 (separator - 4) in
          let text =
            String.sub line (separator + 1) (String.length line - separator - 1)
          in
          if valid_topic topic then Some (Pub (topic, text)) else None
    else None

  let enqueue client line =
    if client.active then client.push (Some (line ^ "\n"))

  let remove_subscription broker client topic =
    client.subscriptions <- String_set.remove topic client.subscriptions;
    match Hashtbl.find_opt broker.subscribers topic with
    | None -> ()
    | Some clients ->
        let remaining = List.filter (fun other -> other != client) clients in
        if remaining = [] then Hashtbl.remove broker.subscribers topic
        else Hashtbl.replace broker.subscribers topic remaining

  let disconnect broker client =
    if client.active then begin
      client.active <- false;
      String_set.iter (remove_subscription broker client) client.subscriptions;
      client.push None
    end

  (* This function never yields: state changes and queue insertion for one
     command are atomic with respect to the other Lwt connection handlers. *)
  let handle broker client line =
    match parse line with
    | None -> enqueue client "ERROR comando"
    | Some (Sub topic) ->
        enqueue client "OK";
        if not (String_set.mem topic client.subscriptions) then begin
          client.subscriptions <- String_set.add topic client.subscriptions;
          let clients =
            match Hashtbl.find_opt broker.subscribers topic with
            | None -> []
            | Some clients -> clients
          in
          Hashtbl.replace broker.subscribers topic (client :: clients);
          match Hashtbl.find_opt broker.retained topic with
          | None -> ()
          | Some text -> enqueue client ("MESSAGE " ^ topic ^ " " ^ text)
        end
    | Some (Unsub topic) ->
        remove_subscription broker client topic;
        enqueue client "OK"
    | Some (Pub (topic, text)) ->
        Hashtbl.replace broker.retained topic text;
        enqueue client "OK";
        let clients =
          match Hashtbl.find_opt broker.subscribers topic with
          | None -> []
          | Some clients -> clients
        in
        List.iter
          (fun subscriber -> enqueue subscriber ("MESSAGE " ^ topic ^ " " ^ text))
          clients
    | Some List ->
        let topics =
          Hashtbl.fold (fun topic _ acc -> topic :: acc) broker.retained []
          |> List.sort String.compare
        in
        enqueue client
          (match topics with [] -> "TOPICS" | _ -> "TOPICS " ^ String.concat " " topics)

  let serve broker flow =
    let outgoing, push = Lwt_stream.create () in
    let client =
      { flow; outgoing; push; subscriptions = String_set.empty; active = true }
    in
    let buffer = Buffer.create 256 in
    let rec writer () =
      Lwt_stream.get outgoing >>= function
      | None -> Lwt.return_unit
      | Some line ->
          Tcp.write client.flow (Cstruct.of_string line) >>= function
          | Ok () -> writer ()
          | Error _ -> Lwt.return_unit
    in
    let consume chunk =
      let length = String.length chunk in
      let rec loop start pos =
        if pos = length then Buffer.add_substring buffer chunk start (pos - start)
        else if chunk.[pos] = '\n' then begin
          Buffer.add_substring buffer chunk start (pos - start);
          let line = Buffer.contents buffer in
          Buffer.clear buffer;
          handle broker client line;
          loop (pos + 1) (pos + 1)
        end else loop start (pos + 1)
      in
      loop 0 0
    in
    let rec reader () =
      Tcp.read client.flow >>= function
      | Error _ | Ok `Eof -> Lwt.return_unit
      | Ok (`Data data) ->
          consume (Cstruct.to_string data);
          reader ()
    in
    Lwt.finalize
      (fun () -> Lwt.pick [ reader (); writer () ])
      (fun () ->
        disconnect broker client;
        Tcp.close client.flow)

  let start stack =
    let broker = { retained = Hashtbl.create 32; subscribers = Hashtbl.create 32 } in
    Tcp.listen (Stack.tcp stack) ~port:7002 (fun flow ->
        Lwt.catch (fun () -> serve broker flow) (fun _ -> Lwt.return_unit));
    Stack.listen stack
end
