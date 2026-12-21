open Lwt.Infix
open Sensor_debounce

let () =
  let stream, push = Lwt_stream.create () in
  let emit update =
    Printf.printf "%s: %.1f\n%!" update.sensor update.value;
    Lwt.return_unit
  in
  let producer () =
    push (Some { sensor = "temperatura"; value = 20.0 });
    push (Some { sensor = "umidita"; value = 45.0 });
    Lwt_unix.sleep 0.05 >>= fun () ->
    push (Some { sensor = "temperatura"; value = 21.0 });
    Lwt_unix.sleep 0.15 >>= fun () ->
    push (Some { sensor = "umidita"; value = 46.0 });
    push None;
    Lwt.return_unit
  in
  Lwt_main.run
    (Lwt.join [ run ~quiet_period:0.1 ~emit stream; producer () ])
