type subscribe_error = Closed

type subscription = {
  topic : string;
  capacity : int;
  queue : string Queue.t;
  mutable closed : bool;
  mutable pending : string option Lwt.u option;
  mutable remove : unit -> unit;
}

type t = {
  topics : (string, subscription list) Hashtbl.t;
  mutable closed : bool;
}

let create () = { topics = Hashtbl.create 16; closed = false }

let subscribe bus ~topic ~capacity =
  if capacity <= 0 then invalid_arg "Topic_bus.subscribe: capacity must be positive";
  if bus.closed then Error Closed
  else begin
    let sub = {
      topic; capacity; queue = Queue.create (); closed = false;
      pending = None; remove = (fun () -> ());
    } in
    sub.remove <- (fun () ->
      match Hashtbl.find_opt bus.topics topic with
      | None -> ()
      | Some subscribers ->
          let remaining = List.filter (fun other -> other != sub) subscribers in
          if remaining = [] then Hashtbl.remove bus.topics topic
          else Hashtbl.replace bus.topics topic remaining);
    let subscribers = Option.value ~default:[] (Hashtbl.find_opt bus.topics topic) in
    Hashtbl.replace bus.topics topic (sub :: subscribers);
    Ok sub
  end

let unsubscribe sub =
  if not sub.closed then begin
    sub.closed <- true;
    sub.remove ();
    sub.remove <- (fun () -> ());
    Queue.clear sub.queue;
    match sub.pending with
    | None -> ()
    | Some wakener ->
        sub.pending <- None;
        Lwt.wakeup_later wakener None
  end

let close bus =
  if not bus.closed then begin
    bus.closed <- true;
    let subscribers = Hashtbl.fold (fun _ subs acc -> List.rev_append subs acc) bus.topics [] in
    List.iter unsubscribe subscribers;
    Hashtbl.clear bus.topics
  end

let publish bus ~topic message =
  if bus.closed then 0
  else
    match Hashtbl.find_opt bus.topics topic with
    | None -> 0
    | Some subscribers ->
        List.fold_left (fun count sub ->
          if sub.closed then count
          else begin
            (match sub.pending with
             | Some wakener ->
                 sub.pending <- None;
                 Lwt.wakeup_later wakener (Some message)
             | None ->
                 if Queue.length sub.queue = sub.capacity then ignore (Queue.take sub.queue);
                 Queue.add message sub.queue);
            count + 1
          end) 0 subscribers

let next sub =
  if sub.closed then Lwt.return_none
  else if Option.is_some sub.pending then
    invalid_arg "Topic_bus.next: a read is already pending"
  else if not (Queue.is_empty sub.queue) then Lwt.return_some (Queue.take sub.queue)
  else begin
    let promise, wakener = Lwt.task () in
    sub.pending <- Some wakener;
    Lwt.on_cancel promise (fun () ->
      match sub.pending with
      | Some current when current == wakener -> sub.pending <- None
      | _ -> ());
    promise
  end
