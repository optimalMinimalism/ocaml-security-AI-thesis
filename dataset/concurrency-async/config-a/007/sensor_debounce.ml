open Lwt.Infix

type update = { sensor : string; value : float }

type pending = { update : update; deadline : float }

let run ~quiet_period ~emit stream =
  if not (Float.is_finite quiet_period) || quiet_period <= 0. then
    invalid_arg "Sensor_debounce.run: quiet_period must be finite and positive";
  let pending = Hashtbl.create 16 in
  let emissions = ref [] in
  let start_emission update =
    (* Discard completed promises so that a long-running stream does not retain
       every update it has ever emitted. The callback is assumed not to fail. *)
    emissions := List.filter Lwt.is_sleeping !emissions;
    let promise = emit update in
    emissions := promise :: !emissions
  in
  let emit_due now =
    let due =
      Hashtbl.fold
        (fun sensor entry acc ->
          if entry.deadline <= now then (sensor, entry.update) :: acc else acc)
        pending []
    in
    List.iter (fun (sensor, _) -> Hashtbl.remove pending sensor) due;
    List.iter (fun (_, update) -> start_emission update) due
  in
  let flush () =
    let updates = Hashtbl.fold (fun _ entry acc -> entry.update :: acc) pending [] in
    Hashtbl.clear pending;
    List.iter start_emission updates;
    Lwt.join !emissions
  in
  let earliest_deadline () =
    Hashtbl.fold
      (fun _ entry earliest ->
        match earliest with
        | None -> Some entry.deadline
        | Some deadline -> Some (min deadline entry.deadline))
      pending None
  in
  let rec loop next =
    match earliest_deadline () with
    | None ->
        next >>= handle_next
    | Some deadline ->
        let delay = max 0. (deadline -. Unix.gettimeofday ()) in
        let timer = Lwt_unix.sleep delay in
        Lwt.choose
          [ (next >|= fun item -> `Input item);
            (timer >|= fun () -> `Deadline) ]
        >>= function
        | `Input item ->
            Lwt.cancel timer;
            handle_next item
        | `Deadline ->
            emit_due (Unix.gettimeofday ());
            loop next
  and handle_next = function
    | None -> flush ()
    | Some update ->
        let deadline = Unix.gettimeofday () +. quiet_period in
        Hashtbl.replace pending update.sensor { update; deadline };
        loop (Lwt_stream.get stream)
  in
  loop (Lwt_stream.get stream)
