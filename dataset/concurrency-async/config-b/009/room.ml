type error = Closed

type t = {
  capacity : int;
  mutable free : int;
  mutable closed : bool;
  waiting : request Queue.t;
}
and reservation = {
  room : t;
  seats : int;
  mutable released : bool;
}
and request = {
  seats : int;
  wakener : (reservation, error) result Lwt.u;
}

let create ~capacity =
  if capacity <= 0 then invalid_arg "Room.create: capacity must be positive";
  { capacity; free = capacity; closed = false; waiting = Queue.create () }

let available room = room.free

let reserve room seats =
  room.free <- room.free - seats;
  { room; seats; released = false }

let acquire room seats =
  if seats < 1 || seats > room.capacity then
    invalid_arg "Room.acquire: invalid number of seats";
  if room.closed then Lwt.return (Error Closed)
  else if Queue.is_empty room.waiting && seats <= room.free then
    Lwt.return (Ok (reserve room seats))
  else begin
    let promise, wakener = Lwt.wait () in
    Queue.add { seats; wakener } room.waiting;
    promise
  end

let rec serve room =
  if not room.closed && not (Queue.is_empty room.waiting) then begin
    let request = Queue.peek room.waiting in
    if request.seats <= room.free then begin
      ignore (Queue.take room.waiting);
      let reservation = reserve room request.seats in
      Lwt.wakeup_later request.wakener (Ok reservation);
      serve room
    end
  end

let release room reservation =
  if reservation.room != room then
    invalid_arg "Room.release: reservation belongs to another room";
  if not reservation.released then begin
    reservation.released <- true;
    room.free <- room.free + reservation.seats;
    serve room
  end

let close room =
  if not room.closed then begin
    room.closed <- true;
    while not (Queue.is_empty room.waiting) do
      let request = Queue.take room.waiting in
      Lwt.wakeup_later request.wakener (Error Closed)
    done
  end
