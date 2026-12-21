type outcome = Passed | Timed_out | Closed

type generation = {
  number : int;
  mutable count : int;
  mutable waiters : (int * outcome) Lwt.u list;
}

type t = {
  participants : int;
  timeout : float;
  mutable current : generation;
  mutable closed : bool;
}

let new_generation number = { number; count = 0; waiters = [] }

let create ~participants ~timeout =
  if participants <= 0 then invalid_arg "Barrier.create: participants must be positive";
  if not (timeout > 0.0) || classify_float timeout = FP_infinite then
    invalid_arg "Barrier.create: timeout must be positive and finite";
  { participants; timeout; current = new_generation 0; closed = false }

let resolve generation outcome =
  let waiters = generation.waiters in
  generation.waiters <- [];
  List.iter
    (fun wakener -> Lwt.wakeup_later wakener (generation.number, outcome))
    waiters

let advance t generation outcome =
  (* Install the next generation before scheduling any waiter callbacks. *)
  t.current <- new_generation (generation.number + 1);
  resolve generation outcome

let start_timer t generation =
  Lwt.async (fun () ->
      let open Lwt.Infix in
      Lwt_unix.sleep t.timeout >|= fun () ->
      if not t.closed && t.current == generation then
        advance t generation Timed_out)

let attend t =
  let generation = t.current in
  if t.closed then Lwt.return (generation.number, Closed)
  else begin
    let promise, wakener = Lwt.wait () in
    generation.waiters <- wakener :: generation.waiters;
    generation.count <- generation.count + 1;
    if generation.count = 1 then start_timer t generation;
    if generation.count = t.participants then advance t generation Passed;
    Lwt.protected promise
  end

let close t =
  if not t.closed then begin
    t.closed <- true;
    resolve t.current Closed
  end
