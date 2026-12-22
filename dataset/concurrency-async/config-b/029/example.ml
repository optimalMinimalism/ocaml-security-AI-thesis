open Lwt.Infix

let show label = function
  | Ok response -> Printf.printf "%s: %s\n%!" label response
  | Error Request_mux.Timeout -> Printf.printf "%s: Timeout\n%!" label
  | Error (Request_mux.Send_error message) ->
      Printf.printf "%s: Send_error(%s)\n%!" label message
  | Error Request_mux.Closed -> Printf.printf "%s: Closed\n%!" label

let main () =
  let inbox = ref None in
  let deliver id response =
    match !inbox with
    | Some mux -> Request_mux.deliver mux id response
    | None -> failwith "Trasporto non inizializzato"
  in
  let send id payload =
    Printf.printf "invio %d: %s\n%!" id payload;
    Lwt.return (Ok ())
  in
  let mux = Request_mux.create ~send in
  inbox := Some mux;
  let first = Request_mux.request mux ~timeout:1.0 "prima" in
  let second = Request_mux.request mux ~timeout:1.0 "seconda" in
  let third = Request_mux.request mux ~timeout:0.1 "terza" in
  (* Trasporto simulato: le risposte arrivano in ordine inverso.
     Nessuna risposta viene consegnata per la terza richiesta. *)
  let transport =
    Lwt_unix.sleep 0.01 >>= fun () ->
    deliver 1 "risposta alla seconda";
    Lwt_unix.sleep 0.01 >>= fun () ->
    deliver 0 "risposta alla prima";
    deliver 0 "duplicato ignorato";
    deliver 999 "identificatore sconosciuto ignorato";
    Lwt.return_unit
  in
  let observe label promise = promise >|= show label in
  Lwt.finalize
    (fun () ->
      Lwt.join [
        transport;
        observe "prima" first;
        observe "seconda" second;
        observe "terza" third;
      ] >>= fun () ->
      Request_mux.close mux;
      Request_mux.close mux;
      Request_mux.request mux ~timeout:1.0 "dopo close"
      >|= show "dopo close")
    (fun () -> Request_mux.close mux; Lwt.return_unit)

let () = Lwt_main.run (main ())
