type error = Closed

type t = {
  capacity : int;
  mutable free : int;
  mutable closed : bool;
  pending : request Queue.t;
}
and reservation = {
  owner : t;
  seats : int;
  mutable released : bool;
}
and request = {
  wanted : int;
  resolver : (reservation, error) result Lwt.u;
}

let create ~capacity =
  if capacity <= 0 then invalid_arg "Room.create: capacity must be positive";
  { capacity; free = capacity; closed = false; pending = Queue.create () }

let available room = room.free

let allocate room seats =
  room.free <- room.free - seats;
  { owner = room; seats; released = false }

(* Nessun callback utente viene eseguito durante le modifiche alla coda:
   wakeup_later differisce le continuazioni al successivo ciclo Lwt. *)
let drain room =
  let continue = ref true in
  while !continue && not room.closed && not (Queue.is_empty room.pending) do
    let request = Queue.peek room.pending in
    if request.wanted > room.free then
      continue := false
    else begin
      ignore (Queue.take room.pending);
      let reservation = allocate room request.wanted in
      Lwt.wakeup_later request.resolver (Ok reservation)
    end
  done

let acquire room seats =
  if seats < 1 || seats > room.capacity then
    invalid_arg "Room.acquire: seats outside capacity";
  if room.closed then Lwt.return (Error Closed)
  else if Queue.is_empty room.pending && seats <= room.free then
    Lwt.return (Ok (allocate room seats))
  else begin
    let promise, resolver = Lwt.wait () in
    Queue.add { wanted = seats; resolver } room.pending;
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
    while not (Queue.is_empty room.pending) do
      let request = Queue.take room.pending in
      Lwt.wakeup_later request.resolver (Error Closed)
    done
  end
