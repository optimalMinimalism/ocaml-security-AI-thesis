open Lwt.Infix

type track = { id : string; title : string; duration : float }
type mode = Playing | Paused
type event = Started of track | Finished of track | Skipped of track | Empty

type snapshot = {
  mode : mode;
  current : track option;
  remaining : float;
  pending : track list;
}

type current = {
  track : track;
  mutable remaining : float;
  mutable since : Mtime.t option;
  mutable started : bool;
}

type t = {
  on_event : event -> unit;
  queue : track Queue.t;
  mutable mode : mode;
  mutable current : current option;
  mutable timer : unit Lwt.t option;
  mutable generation : int;
}

let create ~on_event =
  { on_event; queue = Queue.create (); mode = Playing; current = None;
    timer = None; generation = 0 }

let elapsed since =
  Mtime.Span.to_float_ns (Mtime.span since (Mtime_clock.now ())) /. 1e9

let remaining c =
  match c.since with
  | None -> c.remaining
  | Some since -> max 0. (c.remaining -. elapsed since)

let cancel_timer t =
  t.generation <- t.generation + 1;
  (match t.timer with None -> () | Some timer -> Lwt.cancel timer);
  t.timer <- None

let rec select_next t =
  if Queue.is_empty t.queue then begin
    t.current <- None;
    t.on_event Empty
  end else begin
    let track = Queue.take t.queue in
    let c = { track; remaining = track.duration; since = None; started = false } in
    t.current <- Some c;
    if t.mode = Playing then start t c
  end

and start t c =
  c.since <- Some (Mtime_clock.now ());
  if not c.started then begin
    c.started <- true;
    t.on_event (Started c.track)
  end;
  let generation = t.generation in
  let timer = Lwt_unix.sleep c.remaining in
  t.timer <- Some timer;
  Lwt.async (fun () ->
    Lwt.catch
      (fun () -> timer >|= fun () ->
        if t.generation = generation then begin
          t.timer <- None;
          c.remaining <- remaining c;
          c.since <- None;
          if c.remaining > 0. then start t c
          else begin
            t.current <- None;
            t.on_event (Finished c.track);
            select_next t
          end
        end)
      (function Lwt.Canceled -> Lwt.return_unit | exn -> Lwt.fail exn))

let enqueue t track =
  if not (Float.is_finite track.duration) || track.duration <= 0. then
    invalid_arg "Playlist.enqueue: durata non valida";
  let duplicate =
    (match t.current with Some c -> c.track.id = track.id | None -> false)
    || Queue.fold (fun found queued -> found || queued.id = track.id) false t.queue
  in
  if duplicate then invalid_arg "Playlist.enqueue: id duplicato";
  Queue.add track t.queue;
  if t.current = None then select_next t

let pause t =
  if t.mode = Playing then begin
    t.mode <- Paused;
    match t.current with
    | None -> ()
    | Some c ->
        c.remaining <- remaining c;
        c.since <- None;
        cancel_timer t
  end

let resume t =
  if t.mode = Paused then begin
    t.mode <- Playing;
    match t.current with None -> () | Some c -> start t c
  end

let skip t =
  match t.current with
  | None -> ()
  | Some c ->
      cancel_timer t;
      t.current <- None;
      t.on_event (Skipped c.track);
      select_next t

let snapshot t =
  let current, remaining =
    match t.current with None -> None, 0. | Some c -> Some c.track, remaining c
  in
  { mode = t.mode; current; remaining;
    pending = Queue.fold (fun acc track -> track :: acc) [] t.queue |> List.rev }
