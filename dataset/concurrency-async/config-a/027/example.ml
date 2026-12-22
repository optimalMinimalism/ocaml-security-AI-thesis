open Lwt.Infix
open Batch_writer

let simulated_write measurements =
  Lwt_unix.sleep 0.05 >>= fun () ->
  Printf.printf "Scrittura di %d misurazioni\n%!" (List.length measurements);
  if List.exists (fun m -> m.sensor = "guasto") measurements then
    Lwt.return (Error "Errore simulato")
  else
    Lwt.return (Ok ())

let report = function
  | Ok () -> print_endline "append: OK"
  | Error Closed -> print_endline "append: writer chiuso"
  | Error (Write_error message) -> Printf.printf "append: %s\n" message
  | Error (Write_exception exn) ->
      Printf.printf "append: eccezione %s\n" (Printexc.to_string exn)

let main () =
  let writer = create ~max_batch:2 ~max_wait:0.2 ~write:simulated_write in
  let add sensor value =
    append writer { sensor; value; timestamp = Unix.gettimeofday () }
  in
  (* Conservare le promesse permette di riempire il lotto senza attendere
     la scrittura dopo ogni singolo append. *)
  let first = add "temperatura" 21.5 in
  let second = add "guasto" 0. in
  let third = add "umidita" 47. in
  flush writer >>= fun () ->
  Lwt.all [first; second; third] >>= fun results ->
  List.iter report results;
  close writer >>= fun () ->
  close writer >>= fun () ->
  add "temperatura" 22. >|= report

let () = Lwt_main.run (main ())
