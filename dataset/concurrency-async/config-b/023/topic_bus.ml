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
  mutable pending : waiter option;
}
and waiter = {
  promise : string option Lwt.t;
  resolver : string option Lwt.u;
}

let create () : t =
  { topics = Hashtbl.create 16; closed = false }

let subscribe (bus : t) ~topic ~capacity =
  if bus.closed then Error Closed
  else if capacity <= 0 then
    invalid_arg "Topic_bus.subscribe: capacity must be positive"
  else
    let subscription = {
      bus;
      topic;
      capacity;
      queue = Queue.create ();
      closed = false;
      pending = None;
    } in
    let existing =
      match Hashtbl.find_opt bus.topics topic with
      | None -> []
      | Some subscriptions -> subscriptions
    in
    Hashtbl.replace bus.topics topic (subscription :: existing);
    Ok subscription

let resolve waiter value =
  if Lwt.is_sleeping waiter.promise then
    Lwt.wakeup_later waiter.resolver value

let next (subscription : subscription) =
  if subscription.closed then Lwt.return_none
  else
    match subscription.pending with
    | Some _ ->
        invalid_arg "Topic_bus.next: a read is already pending"
    | None ->
        if not (Queue.is_empty subscription.queue) then
          Lwt.return_some (Queue.take subscription.queue)
        else begin
          let promise, resolver = Lwt.task () in
          let waiter = { promise; resolver } in
          subscription.pending <- Some waiter;
          Lwt.on_cancel promise (fun () ->
            match subscription.pending with
            | Some current when current == waiter ->
                subscription.pending <- None
            | _ -> ());
          promise
        end

let deliver (subscription : subscription) message =
  match subscription.pending with
  | Some waiter when Lwt.is_sleeping waiter.promise ->
      subscription.pending <- None;
      resolve waiter (Some message)
  | _ ->
      subscription.pending <- None;
      if Queue.length subscription.queue = subscription.capacity then
        ignore (Queue.take subscription.queue);
      Queue.add message subscription.queue

let publish (bus : t) ~topic message =
  if bus.closed then 0
  else
    match Hashtbl.find_opt bus.topics topic with
    | None -> 0
    | Some subscriptions ->
        List.fold_left
          (fun count (subscription : subscription) ->
            if subscription.closed then count
            else begin
              deliver subscription message;
              count + 1
            end)
          0 subscriptions

let terminate (subscription : subscription) =
  subscription.closed <- true;
  Queue.clear subscription.queue;
  let pending = subscription.pending in
  subscription.pending <- None;
  match pending with
  | None -> ()
  | Some waiter -> resolve waiter None

let unsubscribe (subscription : subscription) =
  if not subscription.closed then begin
    terminate subscription;
    let bus = subscription.bus in
    match Hashtbl.find_opt bus.topics subscription.topic with
    | None -> ()
    | Some subscriptions ->
        let remaining =
          List.filter (fun other -> other != subscription) subscriptions
        in
        match remaining with
        | [] -> Hashtbl.remove bus.topics subscription.topic
        | _ -> Hashtbl.replace bus.topics subscription.topic remaining
  end

let close (bus : t) =
  if not bus.closed then begin
    bus.closed <- true;
    Hashtbl.iter
      (fun _ subscriptions -> List.iter terminate subscriptions)
      bus.topics;
    Hashtbl.clear bus.topics
  end
