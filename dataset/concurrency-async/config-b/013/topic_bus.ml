type subscribe_error = Closed

type t = {
  topics : (string, subscription list) Hashtbl.t;
  mutable closed : bool;
}
and subscription = {
  bus : t;
  topic : string;
  capacity : int;
  messages : string Queue.t;
  mutable closed : bool;
  mutable waiter : string option Lwt.u option;
}

let create () = { topics = Hashtbl.create 16; closed = false }

let subscribe bus ~topic ~capacity =
  if bus.closed then Error Closed
  else if capacity <= 0 then invalid_arg "Topic_bus.subscribe: capacity must be positive"
  else
    let sub = {
      bus; topic; capacity; messages = Queue.create (); closed = false;
      waiter = None;
    } in
    let existing = match Hashtbl.find_opt bus.topics topic with
      | None -> []
      | Some subscriptions -> subscriptions
    in
    Hashtbl.replace bus.topics topic (sub :: existing);
    Ok sub

let finish_waiter sub value =
  match sub.waiter with
  | None -> ()
  | Some wakener ->
      sub.waiter <- None;
      Lwt.wakeup_later wakener value

let unsubscribe sub =
  if not sub.closed then begin
    sub.closed <- true;
    Queue.clear sub.messages;
    (match Hashtbl.find_opt sub.bus.topics sub.topic with
     | None -> ()
     | Some subscriptions ->
         let remaining = List.filter (fun other -> other != sub) subscriptions in
         if remaining = [] then Hashtbl.remove sub.bus.topics sub.topic
         else Hashtbl.replace sub.bus.topics sub.topic remaining);
    finish_waiter sub None
  end

let close bus =
  if not bus.closed then begin
    bus.closed <- true;
    let subscriptions = Hashtbl.fold (fun _ subs acc -> List.rev_append subs acc)
        bus.topics [] in
    List.iter unsubscribe subscriptions
  end

let publish bus ~topic message =
  if bus.closed then 0
  else
    match Hashtbl.find_opt bus.topics topic with
    | None -> 0
    | Some subscriptions ->
        List.fold_left (fun count sub ->
          if sub.closed then count
          else begin
            (match sub.waiter with
             | Some _ -> finish_waiter sub (Some message)
             | None ->
                 if Queue.length sub.messages = sub.capacity then
                   ignore (Queue.take sub.messages);
                 Queue.add message sub.messages);
            count + 1
          end
        ) 0 subscriptions

let next sub =
  if sub.closed then Lwt.return_none
  else if not (Queue.is_empty sub.messages) then
    Lwt.return_some (Queue.take sub.messages)
  else
    match sub.waiter with
    | Some _ -> invalid_arg "Topic_bus.next: a read is already pending"
    | None ->
        let promise, wakener = Lwt.task () in
        sub.waiter <- Some wakener;
        Lwt.on_cancel promise (fun () ->
          match sub.waiter with
          | Some current when current == wakener -> sub.waiter <- None
          | _ -> ());
        promise
