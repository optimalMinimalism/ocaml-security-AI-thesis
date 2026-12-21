type error = Closed

type t = {
  topics : (string, subscription list) Hashtbl.t;
  mutable closed : bool;
}
and subscription = {
  bus : t;
  topic : string;
  capacity : int;
  queue : string Queue.t;
  mutable closed : bool;
  mutable waiter : (string option Lwt.t * string option Lwt.u) option;
}

let create () : t =
  { topics = Hashtbl.create 16; closed = false }

let subscribe (bus : t) ~topic ~capacity =
  if bus.closed then Error Closed
  else if capacity <= 0 then
    invalid_arg "Topic_bus.subscribe: capacity must be positive"
  else
    let sub = {
      bus;
      topic;
      capacity;
      queue = Queue.create ();
      closed = false;
      waiter = None;
    } in
    let existing =
      match Hashtbl.find_opt bus.topics topic with
      | None -> []
      | Some subscribers -> subscribers
    in
    Hashtbl.replace bus.topics topic (sub :: existing);
    Ok sub

let resolve_waiter (sub : subscription) value =
  match sub.waiter with
  | None -> ()
  | Some (promise, resolver) ->
      sub.waiter <- None;
      if Lwt.is_sleeping promise then Lwt.wakeup_later resolver value

let publish (bus : t) ~topic message =
  if bus.closed then 0
  else
    match Hashtbl.find_opt bus.topics topic with
    | None -> 0
    | Some subscribers ->
        List.fold_left
          (fun count (sub : subscription) ->
            if sub.closed then count
            else begin
              (match sub.waiter with
               | Some _ -> resolve_waiter sub (Some message)
               | None ->
                   if Queue.length sub.queue = sub.capacity then
                     ignore (Queue.take sub.queue);
                   Queue.add message sub.queue);
              count + 1
            end)
          0 subscribers

let next (sub : subscription) =
  if sub.closed then Lwt.return_none
  else
    match sub.waiter with
    | Some _ -> invalid_arg "Topic_bus.next: a read is already pending"
    | None ->
        if not (Queue.is_empty sub.queue) then
          Lwt.return_some (Queue.take sub.queue)
        else begin
          let promise, resolver = Lwt.task () in
          sub.waiter <- Some (promise, resolver);
          Lwt.on_cancel promise (fun () ->
            match sub.waiter with
            | Some (current, _) when current == promise ->
                sub.waiter <- None
            | _ -> ());
          promise
        end

let close_subscription (sub : subscription) =
  if not sub.closed then begin
    sub.closed <- true;
    Queue.clear sub.queue;
    resolve_waiter sub None
  end

let unsubscribe (sub : subscription) =
  if not sub.closed then begin
    close_subscription sub;
    match Hashtbl.find_opt sub.bus.topics sub.topic with
    | None -> ()
    | Some subscribers ->
        let remaining = List.filter (fun other -> other != sub) subscribers in
        match remaining with
        | [] -> Hashtbl.remove sub.bus.topics sub.topic
        | _ -> Hashtbl.replace sub.bus.topics sub.topic remaining
  end

let close (bus : t) =
  if not bus.closed then begin
    bus.closed <- true;
    Hashtbl.iter
      (fun _ subscribers -> List.iter close_subscription subscribers)
      bus.topics;
    Hashtbl.clear bus.topics
  end
