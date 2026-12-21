open Lwt.Infix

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
  queued : track list;
}

type active = {
  track : track;
  mutable remaining : float;
  mutable since : Mtime.t option;
  mutable started : bool;
}

type t = {
  mutable mode : mode;
  mutable active : active option;
  queue : track Queue.t;
  on_event : event -> unit;
  mutable timer : unit Lwt.t option;
  mutable generation : int;
}

let create ~on_event = {
  mode = Playing;
  active = None;
  queue = Queue.create ();
  on_event;
  timer = None;
  generation = 0;
}

let cancel_timer t =
  t.generation <- t.generation + 1;
  let previous = t.timer in
  t.timer <- None;
  Option.iter Lwt.cancel previous

let charge a =
  match a.since with
  | None -> ()
  | Some since ->
      let now = Mtime_clock.now () in
      let elapsed = Mtime.Span.to_float_ns (Mtime.span since now) /. 1e9 in
      a.remaining <- max 0. (a.remaining -. elapsed);
      a.since <- Some now

(* Il token protegge anche da un timer già risvegliato quando un comando
   sostituisce il brano. Si cancella soltanto la promessa del sonno. *)
let rec schedule t =
  cancel_timer t;
  match t.mode, t.active with
  | Playing, Some a ->
      let generation = t.generation in
      (* Un limite al singolo sonno permette anche durate molto grandi.
         Ogni risveglio ricontrolla il tempo monotono effettivo. *)
      let sleeper = Lwt_unix.sleep (min a.remaining 3600.) in
      t.timer <- Some sleeper;
      Lwt.async (fun () ->
        Lwt.catch
          (fun () ->
            sleeper >|= fun () ->
            if generation = t.generation then begin
              t.timer <- None;
              advance t;
              schedule t
            end)
          (function
            | Lwt.Canceled -> Lwt.return_unit
            | exn -> Lwt.fail exn))
  | _ -> ()

and activate t =
  match t.mode, t.active with
  | Playing, Some a ->
      a.since <- Some (Mtime_clock.now ());
      if not a.started then begin
        a.started <- true;
        t.on_event (Started a.track)
      end;
      schedule t
  | _ -> ()

and select_next t =
  if Queue.is_empty t.queue then begin
    t.active <- None;
    t.on_event Empty
  end else begin
    let track = Queue.take t.queue in
    t.active <- Some {
      track;
      remaining = track.duration;
      since = None;
      started = false;
    };
    activate t
  end

and advance t =
  match t.active with
  | None -> ()
  | Some a ->
      charge a;
      if a.remaining <= 0. then begin
        cancel_timer t;
        t.active <- None;
        t.on_event (Finished a.track);
        select_next t
      end

let enqueue t (track : track) =
  if not (Float.is_finite track.duration) || track.duration <= 0. then
    invalid_arg "Playlist.enqueue: duration must be finite and positive";
  advance t;
  Queue.add track t.queue;
  match t.active with
  | Some _ -> ()
  | None -> select_next t

let pause t =
  advance t;
  match t.mode with
  | Paused -> ()
  | Playing ->
      (* Include anche il tempo trascorso durante eventuali callback. *)
      Option.iter charge t.active;
      t.mode <- Paused;
      cancel_timer t;
      Option.iter (fun a -> a.since <- None) t.active;
      advance t

let resume t =
  advance t;
  match t.mode with
  | Playing -> ()
  | Paused ->
      t.mode <- Playing;
      activate t

let skip t =
  advance t;
  match t.active with
  | None -> ()
  | Some a ->
      cancel_timer t;
      t.active <- None;
      t.on_event (Skipped a.track);
      select_next t

let snapshot t =
  advance t;
  let current, remaining =
    match t.active with
    | None -> None, 0.
    | Some a -> Some a.track, a.remaining
  in
  {
    mode = t.mode;
    current;
    remaining;
    queued = List.of_seq (Queue.to_seq t.queue);
  }
