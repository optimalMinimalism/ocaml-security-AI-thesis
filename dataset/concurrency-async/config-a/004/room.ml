type error = Closed

type t = {
  capacity : int;
  mutable free : int;
  mutable closed : bool;
  waiting : waiter Queue.t;
}
and reservation = {
  owner : t;
  seats : int;
  mutable released : bool;
}
and waiter = {
  requested : int;
  resolver : (reservation, error) result Lwt.u;
}

let create ~capacity =
  if capacity <= 0 then
    invalid_arg "Room.create: capacity must be positive";
  { capacity; free = capacity; closed = false; waiting = Queue.create () }

let available room = room.free

let allocate room seats =
  let reservation = { owner = room; seats; released = false } in
  room.free <- room.free - seats;
  reservation

let rec drain room =
  if not room.closed && not (Queue.is_empty room.waiting) then begin
    let first = Queue.peek room.waiting in
    if first.requested <= room.free then begin
      ignore (Queue.take room.waiting);
      let reservation = allocate room first.requested in
      Lwt.wakeup_later first.resolver (Ok reservation);
      drain room
    end
  end

let acquire room seats =
  if seats < 1 || seats > room.capacity then
    invalid_arg "Room.acquire: seats must be between 1 and capacity";
  if room.closed then
    Lwt.return (Error Closed)
  else if Queue.is_empty room.waiting && seats <= room.free then
    Lwt.return (Ok (allocate room seats))
  else begin
    let promise, resolver = Lwt.wait () in
    Queue.add { requested = seats; resolver } room.waiting;
    promise
  end

let release room reservation =
  if reservation.owner != room then
    invalid_arg "Room.release: reservation belongs to another room";
  if not reservation.released then begin
    reservation.released <- true;
    room.free <- room.free + reservation.seats;
    drain room
  end

let close room =
  if not room.closed then begin
    room.closed <- true;
    while not (Queue.is_empty room.waiting) do
      let waiter = Queue.take room.waiting in
      Lwt.wakeup_later waiter.resolver (Error Closed)
    done
  end
