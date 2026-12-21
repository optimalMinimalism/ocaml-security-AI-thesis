type outcome = Passed | Timed_out | Closed

type generation = {
  number : int;
  mutable arrivals : int;
  promise : (int * outcome) Lwt.t;
  resolver : (int * outcome) Lwt.u;
}

type t = {
  size : int;
  timeout : float;
  mutable current : generation;
  mutable closed : bool;
}

let generation number =
  let promise, resolver = Lwt.wait () in
  { number; arrivals = 0; promise; resolver }

let create n timeout =
  if n <= 0 || not (Float.is_finite timeout) || timeout <= 0. then
    invalid_arg "Barrier.create: invalid participant count or timeout";
  { size = n; timeout; current = generation 0; closed = false }

let finish t g outcome =
  if not t.closed && t.current == g then begin
    t.current <- generation (g.number + 1);
    Lwt.wakeup_later g.resolver (g.number, outcome)
  end

let attend t =
  let g = t.current in
  if t.closed then Lwt.return (g.number, Closed)
  else begin
    g.arrivals <- g.arrivals + 1;
    if g.arrivals = 1 then
      Lwt.async (fun () ->
        let open Lwt.Infix in
        Lwt_unix.sleep t.timeout >|= fun () ->
        finish t g Timed_out);
    if g.arrivals = t.size then finish t g Passed;
    Lwt.protected g.promise
  end

let close t =
  if not t.closed then begin
    t.closed <- true;
    let g = t.current in
    Lwt.wakeup_later g.resolver (g.number, Closed)
  end
