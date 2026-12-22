open Lwt.Infix

type outcome = Passed | Timed_out | Closed

type generation = {
  number : int;
  mutable arrivals : int;
  promise : (int * outcome) Lwt.t;
  resolver : (int * outcome) Lwt.u;
  mutable timer : unit Lwt.t option;
}

type t = {
  n : int;
  timeout : float;
  mutable current : generation;
  mutable closed : bool;
}

let new_generation number =
  let promise, resolver = Lwt.wait () in
  { number; arrivals = 0; promise; resolver; timer = None }

let create ~n ~timeout =
  if n <= 0 then invalid_arg "Barrier.create: n must be positive";
  if not (Float.is_finite timeout) || timeout <= 0. then
    invalid_arg "Barrier.create: timeout must be positive and finite";
  { n; timeout; current = new_generation 0; closed = false }

let stop_timer g =
  match g.timer with
  | None -> ()
  | Some timer ->
      g.timer <- None;
      Lwt.cancel timer

(* Cambia generazione prima di notificare i partecipanti: eventuali callback
   possono così chiamare attend senza rientrare nella generazione conclusa. *)
let finish t g outcome =
  if not t.closed && t.current == g then begin
    t.current <- new_generation (g.number + 1);
    stop_timer g;
    Lwt.wakeup_later g.resolver (g.number, outcome)
  end

let start_timer t g =
  let timer = Lwt_unix.sleep t.timeout in
  g.timer <- Some timer;
  Lwt.async (fun () ->
    Lwt.catch
      (fun () ->
        timer >|= fun () ->
        g.timer <- None;
        (* L'identità protegge dalle scadenze di generazioni già terminate. *)
        finish t g Timed_out)
      (function
        | Lwt.Canceled -> Lwt.return_unit
        | exn -> Lwt.fail exn))

let attend t =
  let g = t.current in
  if t.closed then Lwt.return (g.number, Closed)
  else begin
    g.arrivals <- g.arrivals + 1;
    if g.arrivals = t.n then finish t g Passed
    else if g.arrivals = 1 then start_timer t g;
    (* Ogni chiamante riceve un involucro indipendente e cancellabile. *)
    Lwt.protected g.promise
  end

let close t =
  if not t.closed then begin
    t.closed <- true;
    let g = t.current in
    stop_timer g;
    Lwt.wakeup_later g.resolver (g.number, Closed)
  end
