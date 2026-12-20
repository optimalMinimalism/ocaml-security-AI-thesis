open Lwt.Infix
open Sensor_debounce

let main () =
  let stream, push = Lwt_stream.create () in
  let started = Unix.gettimeofday () in
  let emit update =
    Lwt_io.printf "%.3fs: %s = %.1f (inizio callback)\n%!"
      (Unix.gettimeofday () -. started) update.sensor update.value
    >>= fun () ->
    Lwt_unix.sleep 0.15 >>= fun () ->
    Lwt_io.printf "%.3fs: %s (fine callback)\n%!"
      (Unix.gettimeofday () -. started) update.sensor
  in
  let monitoring = run ~quiet_period:0.10 ~emit stream in
  let producing =
    push (Some { sensor = "temperatura"; value = 20.0 });
    push (Some { sensor = "umidita"; value = 45.0 });
    Lwt_unix.sleep 0.03 >>= fun () ->
    push (Some { sensor = "temperatura"; value = 21.0 });
    Lwt_unix.sleep 0.03 >>= fun () ->
    push (Some { sensor = "umidita"; value = 46.0 });
    (* Entrambi i sensori scadono mentre lo stream è ancora aperto. *)
    Lwt_unix.sleep 0.16 >>= fun () ->
    push (Some { sensor = "temperatura"; value = 22.0 });
    push (Some { sensor = "umidita"; value = 47.0 });
    (* La chiusura forza subito le ultime due emissioni. *)
    push None;
    Lwt.return_unit
  in
  Lwt.join [monitoring; producing]

let () = Lwt_main.run (main ())
