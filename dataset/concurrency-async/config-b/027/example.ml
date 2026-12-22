open Lwt.Infix

let simulated_write measurements =
  Lwt_unix.sleep 0.05 >>= fun () ->
  Printf.printf "Scrittura di %d misurazioni\n%!" (List.length measurements);
  Lwt.return (Ok ())

let report = function
  | Ok () -> print_endline "Misurazione salvata"
  | Error Batch_writer.Closed -> print_endline "Writer chiuso"
  | Error (Batch_writer.Write_error message) ->
      Printf.printf "Errore di scrittura: %s\n" message
  | Error (Batch_writer.Write_exception exn) ->
      Printf.printf "Eccezione: %s\n" (Printexc.to_string exn)

let main () =
  let writer =
    Batch_writer.create ~max_batch:3 ~max_wait:0.2 ~write:simulated_write
  in
  let measurement value : Batch_writer.measurement =
    { sensor = "temperatura"; value; timestamp = Unix.gettimeofday () }
  in
  (* Conservare le promesse senza attenderle subito permette il batching. *)
  let first = Batch_writer.append writer (measurement 21.5) in
  let second = Batch_writer.append writer (measurement 21.7) in
  (* Svuotamento esplicito del lotto parziale. *)
  Batch_writer.flush writer >>= fun () ->
  Lwt.both first second >>= fun (a, b) ->
  report a;
  report b;
  (* Questo lotto viene invece sigillato dal timer. *)
  Batch_writer.append writer (measurement 21.8) >>= fun result ->
  report result;
  Batch_writer.close writer >>= fun () ->
  Batch_writer.close writer >>= fun () ->
  Batch_writer.append writer (measurement 22.0) >|= report

let () = Lwt_main.run (main ())
