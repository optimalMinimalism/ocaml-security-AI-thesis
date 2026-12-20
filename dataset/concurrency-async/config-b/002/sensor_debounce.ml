open Lwt.Infix

type update = { sensor : string; value : float }

type pending = {
  update : update;
  timer : unit Lwt.t;
}

let run ~quiet_period ~emit stream =
  if not (Float.is_finite quiet_period) || quiet_period <= 0. then
    invalid_arg "Sensor_debounce.run: quiet_period must be finite and positive";
  let pending : (string, pending) Hashtbl.t = Hashtbl.create 16 in
  let closed = ref false in
  let in_flight = ref 0 in
  let finished, finish = Lwt.wait () in
  let check_finished () =
    if !closed && Hashtbl.length pending = 0 && !in_flight = 0
       && Lwt.is_sleeping finished
    then Lwt.wakeup_later finish ()
  in
  let launch update =
    incr in_flight;
    (* Registrare la callback non ne attende il completamento. *)
    let callback = Lwt.apply emit update in
    Lwt.on_any callback
      (fun () ->
        decr in_flight;
        check_finished ())
      (fun exn ->
        decr in_flight;
        if Lwt.is_sleeping finished then
          Lwt.wakeup_later_exn finish exn)
  in
  let receive update =
    (match Hashtbl.find_opt pending update.sensor with
     | None -> ()
     | Some previous ->
         Hashtbl.remove pending update.sensor;
         Lwt.cancel previous.timer);
    let entry = { update; timer = Lwt_unix.sleep quiet_period } in
    Hashtbl.replace pending update.sensor entry;
    Lwt.on_success entry.timer (fun () ->
      match Hashtbl.find_opt pending update.sensor with
      | Some current when current == entry ->
          (* Rimuovere prima di invocare codice dell'utente. *)
          Hashtbl.remove pending update.sensor;
          launch entry.update
      | _ -> ())
  in
  let flush () =
    let entries = Hashtbl.fold (fun _ entry acc -> entry :: acc) pending [] in
    (* Nessuna callback viene avviata prima che lo stato sia svuotato. *)
    Hashtbl.clear pending;
    List.iter (fun entry -> Lwt.cancel entry.timer) entries;
    List.iter (fun entry -> launch entry.update) entries;
    closed := true;
    check_finished ()
  in
  let rec read () =
    Lwt_stream.get stream >>= function
    | Some update ->
        receive update;
        read ()
    | None ->
        flush ();
        finished
  in
  read ()
