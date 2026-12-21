open Lwt.Infix

let () =
  let stream, push = Lwt_stream.create () in
  let emit (update : Sensor_debounce.update) =
    Printf.printf "%s: %.1f\n%!" update.sensor update.value;
    Lwt.return_unit
  in
  let producer =
    push (Some { Sensor_debounce.sensor = "temperatura"; value = 20.0 });
    push (Some { Sensor_debounce.sensor = "umidita"; value = 45.0 });
    Lwt_unix.sleep 0.1 >>= fun () ->
    push (Some { Sensor_debounce.sensor = "temperatura"; value = 21.0 });
    Lwt_unix.sleep 0.3 >>= fun () ->
    push (Some { Sensor_debounce.sensor = "umidita"; value = 46.0 });
    push None;
    Lwt.return_unit
  in
  Lwt_main.run
    (Lwt.join [ producer; Sensor_debounce.run ~quiet_period:0.2 ~emit stream ])
