type outcome = Passed | Timed_out | Closed

type generation = {
  number : int;
  mutable arrivals : int;
  mutable waiters : (int * outcome) Lwt.u list;
  mutable timer : unit Lwt.t option;
  mutable finished : bool;
}

type t = {
  n : int;
  timeout : float;
  mutable current : generation;
  mutable closed : bool;
}

let new_generation number =
  { number; arrivals = 0; waiters = []; timer = None; finished = false }

let create ~n ~timeout =
  if n <= 0 then invalid_arg "Barrier.create: n deve essere positivo";
  (match classify_float timeout with
   | FP_nan | FP_infinite ->
       invalid_arg "Barrier.create: timeout deve essere finito"
   | FP_normal | FP_subnormal | FP_zero ->
       if timeout <= 0. then
         invalid_arg "Barrier.create: timeout deve essere positivo");
  { n; timeout; current = new_generation 0; closed = false }

(* Nessun punto di sospensione: la transizione è atomica rispetto alle
   altre operazioni eseguite nello stesso event loop. *)
let finish t g outcome =
  if not g.finished && t.current == g then begin
    g.finished <- true;
    let timer = g.timer in
    g.timer <- None;
    let waiters = List.rev g.waiters in
    g.waiters <- [];
    (match outcome with
     | Passed | Timed_out ->
         t.current <- new_generation (g.number + 1)
     | Closed -> ());
    Option.iter Lwt.cancel timer;
    List.iter
      (fun resolver -> Lwt.wakeup_later resolver (g.number, outcome))
      waiters
  end

let start_timer t g =
  let timer =
    Lwt.catch
      (fun () ->
        Lwt.bind (Lwt_unix.sleep t.timeout) (fun () ->
          (* Non cancellare il timer mentre esegue la propria scadenza. *)
          g.timer <- None;
          if not t.closed && t.current == g && not g.finished then
            finish t g Timed_out;
          Lwt.return_unit))
      (function
        | Lwt.Canceled -> Lwt.return_unit
        | exn -> Lwt.fail exn)
  in
  g.timer <- Some timer;
  Lwt.async (fun () -> timer)

let attend t =
  let g = t.current in
  if t.closed then Lwt.return (g.number, Closed)
  else begin
    (* Lwt.wait, diversamente da Lwt.task, non è cancellabile. *)
    let promise, resolver = Lwt.wait () in
    g.arrivals <- g.arrivals + 1;
    g.waiters <- resolver :: g.waiters;
    if g.arrivals = t.n then
      finish t g Passed
    else if g.arrivals = 1 then
      start_timer t g;
    promise
  end

let close t =
  if not t.closed then begin
    t.closed <- true;
    finish t t.current Closed
  end
