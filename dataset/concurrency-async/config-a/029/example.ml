open Lwt.Infix

let describe = function
  | Ok response -> "Ok " ^ response
  | Error Request_mux.Timeout -> "Timeout"
  | Error (Request_mux.Send_error message) -> "Send_error: " ^ message
  | Error Request_mux.Closed -> "Closed"

let main () =
  let mux_ref = ref None in
  let first = ref None in
  let send id payload =
    match payload with
    | "prima" ->
        first := Some id;
        Lwt.return (Ok ())
    | "seconda" ->
        (match !mux_ref, !first with
         | Some mux, Some first_id ->
             (* Entrambe le risposte arrivano prima che send restituisca,
                nell'ordine inverso rispetto alle richieste. *)
             Printf.printf "Consegna: seconda, prima\n%!";
             Request_mux.deliver mux id "risposta seconda";
             Request_mux.deliver mux first_id "risposta prima";
             (* Una duplicata e un identificatore sconosciuto. *)
             Request_mux.deliver mux id "duplicata";
             Request_mux.deliver mux (-1) "sconosciuta"
         | _ -> failwith "Stato del trasporto simulato non valido");
        Lwt.return (Ok ())
    | _ ->
        (* Invio riuscito, ma nessuna risposta per la terza richiesta. *)
        Lwt.return (Ok ())
  in
  let mux = Request_mux.create ~send in
  mux_ref := Some mux;
  let first_request = Request_mux.request mux ~timeout:1.0 "prima" in
  let second_request = Request_mux.request mux ~timeout:1.0 "seconda" in
  let third_request = Request_mux.request mux ~timeout:0.05 "terza" in
  Lwt.finalize
    (fun () ->
      Lwt.all [first_request; second_request; third_request] >|= fun results ->
      List.iteri
        (fun index result ->
          Printf.printf "Richiesta %d: %s\n%!" (index + 1) (describe result))
        results)
    (fun () -> Request_mux.close mux; Lwt.return_unit)

let () = Lwt_main.run (main ())
