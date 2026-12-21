open Lwt.Infix
open Batch_writer

let write measurements =
  List.iter
    (fun m -> Printf.printf "%s: %g at %g\n%!" m.sensor m.value m.timestamp)
    measurements;
  Lwt.return (Ok ())

let () =
  Lwt_main.run (
    let writer = create ~max_batch:10 ~max_wait:1.0 ~write in
    let a = append writer { sensor = "temperature"; value = 21.5; timestamp = Unix.gettimeofday () } in
    let b = append writer { sensor = "humidity"; value = 48.; timestamp = Unix.gettimeofday () } in
    flush writer >>= fun () ->
    Lwt.both a b >>= fun (ra, rb) ->
    (match ra, rb with
     | Ok (), Ok () -> Printf.printf "Both measurements persisted\n%!"
     | _ -> Printf.printf "At least one write failed\n%!");
    close writer)
