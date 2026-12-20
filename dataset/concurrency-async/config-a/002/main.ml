open Lwt.Infix

let main () =
  let stream, push = Lwt_stream.create () in
  let started = Unix.gettimeofday () in
  let log message =
    Printf.printf "%5.2fs  %s\n%!" (Unix.gettimeofday () -. started) message
  in
  let send sensor value =
    log (Printf.sprintf "ricevuto %s = %.1f" sensor value);
    push (Some Sensor_debounce.{ sensor; value })
  in
  let emit (update : Sensor_debounce.update) =
    log (Printf.sprintf "inizio emissione %s = %.1f"
           update.sensor update.value);
    Lwt_unix.sleep 0.40 >>= fun () ->
    log (Printf.sprintf "fine emissione %s = %.1f"
           update.sensor update.value);
    Lwt.return_unit
  in
  let consumer = Sensor_debounce.run ~quiet_period:0.20 ~emit stream in
  let producer =
    send "temperatura" 20.0;
    send "umidita" 50.0;
    Lwt_unix.sleep 0.05 >>= fun () ->
    send "temperatura" 21.0;
    Lwt_unix.sleep 0.05 >>= fun () ->
    send "umidita" 51.0;
    (* Le prime emissioni partono mentre lo stream è ancora aperto. *)
    Lwt_unix.sleep 0.30 >>= fun () ->
    send "temperatura" 22.0;
    send "umidita" 52.0;
    Lwt_unix.sleep 0.05 >>= fun () ->
    log "chiusura dello stream";
    push None;
    Lwt.return_unit
  in
  Lwt.join [producer; consumer] >>= fun () ->
  log "tutte le emissioni sono concluse";
  Lwt.return_unit

let () = Lwt_main.run (main ())
