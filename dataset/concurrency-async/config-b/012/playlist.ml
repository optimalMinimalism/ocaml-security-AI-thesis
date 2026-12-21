type track = {
  id : string;
  title : string;
  duration : float;
}

type mode = Playing | Paused

type event =
  | Started of track
  | Finished of track
  | Skipped of track
  | Empty

type state = {
  mode : mode;
  current : track option;
  remaining : float option;
  waiting : track list;
}

type current = {
  track : track;
  mutable remaining : float;
  mutable since : Mtime.t option;
  mutable started : bool;
}

type t = {
  on_event : event -> unit;
  waiting : track Queue.t;
  ids : (string, unit) Hashtbl.t;
  mutable mode : mode;
  mutable current : current option;
  mutable timer : unit Lwt.t option;
}

let create ~on_event =
  { on_event; waiting = Queue.create (); ids = Hashtbl.create 32;
    mode = Playing; current = None; timer = None }

let elapsed since =
  Mtime.Span.to_float_ns (Mtime.span since (Mtime_clock.now ())) /. 1e9

let remaining current =
  match current.since with
  | None -> current.remaining
  | Some since -> max 0. (current.remaining -. elapsed since)

let cancel_timer t =
  match t.timer with
  | None -> ()
  | Some timer ->
      t.timer <- None;
      Lwt.cancel timer

let rec select_next t =
  if Queue.is_empty t.waiting then begin
    t.current <- None;
    t.on_event Empty
  end else begin
    let track = Queue.take t.waiting in
    let current =
      { track; remaining = track.duration; since = None; started = false }
    in
    t.current <- Some current;
    if t.mode = Playing then start t current
  end

and start t current =
  current.since <- Some (Mtime_clock.now ());
  if not current.started then begin
    current.started <- true;
    t.on_event (Started current.track)
  end;
  let timer = Lwt_unix.sleep current.remaining in
  t.timer <- Some timer;
  Lwt.async (fun () ->
    Lwt.catch
      (fun () ->
        Lwt.bind timer (fun () ->
          t.timer <- None;
          current.since <- None;
          current.remaining <- 0.;
          t.current <- None;
          t.on_event (Finished current.track);
          select_next t;
          Lwt.return_unit))
      (function Lwt.Canceled -> Lwt.return_unit | exn -> Lwt.fail exn))

let enqueue t track =
  if not (Float.is_finite track.duration) || track.duration <= 0. then
    invalid_arg "Playlist.enqueue: duration must be finite and positive";
  if Hashtbl.mem t.ids track.id then
    invalid_arg "Playlist.enqueue: duplicate track id";
  Hashtbl.add t.ids track.id ();
  match t.current with
  | Some _ -> Queue.add track t.waiting
  | None ->
      let current =
        { track; remaining = track.duration; since = None; started = false }
      in
      t.current <- Some current;
      if t.mode = Playing then start t current

let pause t =
  if t.mode = Playing then begin
    t.mode <- Paused;
    match t.current with
    | None -> ()
    | Some current ->
        current.remaining <- remaining current;
        current.since <- None;
        cancel_timer t
  end

let resume t =
  if t.mode = Paused then begin
    t.mode <- Playing;
    match t.current with
    | None -> ()
    | Some current -> start t current
  end

let skip t =
  match t.current with
  | None -> ()
  | Some current ->
      cancel_timer t;
      t.current <- None;
      t.on_event (Skipped current.track);
      select_next t

let snapshot t =
  let current, remaining =
    match t.current with
    | None -> None, None
    | Some current -> Some current.track, Some (remaining current)
  in
  { mode = t.mode; current; remaining;
    waiting = Queue.fold (fun acc track -> track :: acc) [] t.waiting |> List.rev }
