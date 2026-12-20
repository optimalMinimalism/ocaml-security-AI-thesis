open Lwt.Infix

type update = { sensor : string; value : float }

type event =
  | Input of update option
  | Expired of string * int

type pending = {
  update : update;
  generation : int;
  timer : event Lwt.t;
}

let run ~quiet_period ~emit stream =
  if not (quiet_period > 0. && Float.is_finite quiet_period) then
    invalid_arg "Sensor_debounce.run: quiet_period deve essere finito e positivo";
  let pending = Hashtbl.create 16 in
  let active = Hashtbl.create 16 in
  let sequence = ref 0 in
  let fresh_id () =
    let id = !sequence in
    incr sequence;
    id
  in
  let start_emit update =
    let id = fresh_id () in
    let job = Lwt.apply emit update in
    Hashtbl.add active id job;
    (* Registrare prima il job gestisce anche callback già concluse. *)
    Lwt.on_success job (fun () -> Hashtbl.remove active id)
  in
  let read () =
    Lwt_stream.get stream >|= fun update -> Input update
  in
  let replace update =
    (match Hashtbl.find_opt pending update.sensor with
     | None -> ()
     | Some previous ->
         Hashtbl.remove pending update.sensor;
         Lwt.cancel previous.timer);
    let generation = fresh_id () in
    let timer =
      Lwt_unix.sleep quiet_period >|= fun () ->
      Expired (update.sensor, generation)
    in
    Hashtbl.replace pending update.sensor { update; generation; timer }
  in
  let flush () =
    let remaining =
      Hashtbl.fold (fun _ entry entries -> entry :: entries) pending []
    in
    (* Tutti i valori escono dallo stato prima di qualsiasi callback. *)
    Hashtbl.clear pending;
    List.iter (fun entry -> Lwt.cancel entry.timer) remaining;
    List.iter (fun entry -> start_emit entry.update) remaining;
    Lwt.join (Hashtbl.fold (fun _ job jobs -> job :: jobs) active [])
  in
  let rec loop next_input =
    let events =
      Hashtbl.fold (fun _ entry events -> entry.timer :: events)
        pending [next_input]
    in
    (* choose conserva la lettura e i timer che non hanno vinto. *)
    Lwt.choose events >>= function
    | Input None -> flush ()
    | Input (Some update) ->
        replace update;
        loop (read ())
    | Expired (sensor, generation) ->
        (match Hashtbl.find_opt pending sensor with
         | Some entry when entry.generation = generation ->
             Hashtbl.remove pending sensor;
             start_emit entry.update
         | _ -> ());
        (* Riutilizzare la stessa lettura evita di consumare più elementi
           contemporaneamente quando scadono diversi sensori. *)
        loop next_input
  in
  loop (read ())
