open Batch_writer

let write measurements =
  Lwt.bind (Lwt_unix.sleep 0.05) (fun () ->
    List.iter
      (fun m -> Printf.printf "%s: %g at %g\n%!" m.sensor m.value m.timestamp)
      measurements;
    Lwt.return (Ok ()))

let describe = function
  | Ok () -> "written"
  | Error Closed -> "closed"
  | Error (Write_error message) -> "write error: " ^ message
  | Error (Write_exception exn) -> "write exception: " ^ Printexc.to_string exn

let main () =
  let writer = create ~max_batch:10 ~max_wait:1.0 ~write in
  let first = append writer { sensor = "temperature"; value = 21.5; timestamp = 1.0 } in
  let second = append writer { sensor = "humidity"; value = 45.0; timestamp = 2.0 } in
  Lwt.bind (flush writer) (fun () ->
    Lwt.bind first (fun first_result ->
      Lwt.bind second (fun second_result ->
        Printf.printf "Results: %s, %s\n%!" (describe first_result) (describe second_result);
        close writer)))

let () = Lwt_main.run (main ())
