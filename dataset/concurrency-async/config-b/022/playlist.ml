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

type snapshot = {
  mode : mode;
  current : track option;
  remaining : float;
  waiting : track list;
}

type active = {
  track : track;
  mutable remaining : float;
  mutable since : float option;
  mutable started : bool;
}

type t = {
  on_event : event -> unit;
  mutable mode : mode;
  mutable current : active option;
  waiting : track Queue.t;
  ids : (string, unit) Hashtbl.t;
  mutable timer : unit Lwt.t option;
  mutable epoch : unit ref;
}

let now () = Mtime.Span.to_float_ns (Mtime_clock.elapsed ()) /. 1e9

let create ~on_event = {
  on_event;
  mode = Playing;
  current = None;
  waiting = Queue.create ();
  ids = Hashtbl.create 32;
  timer = None;
  epoch = ref ();
}

let start_if_playing t a timestamp =
  match t.mode with
  | Paused -> ()
  | Playing ->
      a.since <- Some timestamp;
      if not a.started then begin
        a.started <- true;
        t.on_event (Started a.track)
      end

(* Called only when the previous current track has been removed. *)
let advance t timestamp =
  if Queue.is_empty t.waiting then
    t.on_event Empty
  else begin
    let track = Queue.take t.waiting in
    let a = {
      track;
      remaining = track.duration;
      since = None;
      started = false;
    } in
    t.current <- Some a;
    start_if_playing t a timestamp
  end

(* Time beyond a completion is not charged to the next track: that track
   starts when its Started event is delivered by the event loop. *)
let settle t timestamp =
  match t.current with
  | None -> ()
  | Some a ->
      match a.since with
      | None -> ()
      | Some previous ->
          let elapsed = max 0. (timestamp -. previous) in
          a.remaining <- max 0. (a.remaining -. elapsed);
          a.since <- Some timestamp;
          if a.remaining <= 0. then begin
            t.current <- None;
            t.on_event (Finished a.track);
            advance t timestamp
          end

let cancel_timer t =
  t.epoch <- ref ();
  let old = t.timer in
  t.timer <- None;
  Option.iter Lwt.cancel old

let rec arm t =
  cancel_timer t;
  match t.mode, t.current with
  | Playing, Some a ->
      let epoch = t.epoch in
      (* Bounded sleeps also support very large finite durations. *)
      let delay = min 86400. a.remaining in
      let task =
        Lwt.bind (Lwt_unix.sleep delay) (fun () ->
          if t.epoch == epoch then begin
            (* Do not cancel the promise currently executing. *)
            t.timer <- None;
            settle t (now ());
            arm t
          end;
          Lwt.return_unit)
      in
      t.timer <- Some task;
      Lwt.async (fun () -> task)
  | _ -> ()

let enqueue t track =
  if not (Float.is_finite track.duration) || track.duration <= 0. then
    invalid_arg "Playlist.enqueue: duration must be finite and positive";
  if Hashtbl.mem t.ids track.id then
    invalid_arg "Playlist.enqueue: duplicate track id";
  let timestamp = now () in
  settle t timestamp;
  Hashtbl.add t.ids track.id ();
  begin match t.current with
  | Some _ -> Queue.add track t.waiting
  | None ->
      let a = {
        track;
        remaining = track.duration;
        since = None;
        started = false;
      } in
      t.current <- Some a;
      start_if_playing t a timestamp
  end;
  arm t

let pause t =
  let timestamp = now () in
  settle t timestamp;
  begin match t.mode with
  | Paused -> ()
  | Playing ->
      t.mode <- Paused;
      Option.iter (fun a -> a.since <- None) t.current
  end;
  arm t

let resume t =
  let timestamp = now () in
  settle t timestamp;
  begin match t.mode with
  | Playing -> ()
  | Paused ->
      t.mode <- Playing;
      Option.iter (fun a -> start_if_playing t a timestamp) t.current
  end;
  arm t

let skip t =
  let timestamp = now () in
  settle t timestamp;
  begin match t.current with
  | None -> ()
  | Some a ->
      t.current <- None;
      t.on_event (Skipped a.track);
      advance t timestamp
  end;
  arm t

let snapshot t =
  settle t (now ());
  arm t;
  let current, remaining =
    match t.current with
    | None -> None, 0.
    | Some a -> Some a.track, a.remaining
  in
  {
    mode = t.mode;
    current;
    remaining;
    waiting = List.of_seq (Queue.to_seq t.waiting);
  }
