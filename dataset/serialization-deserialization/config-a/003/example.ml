open Thermostat_codec

let encode_exn measurement =
  match encode measurement with
  | Ok bytes -> bytes
  | Error _ -> failwith "Misura non rappresentabile"

let () =
  let first = {
    sensor_id = 42;
    timestamp = 1700000000L;
    temperature = None;
  } in
  let second = {
    sensor_id = 65535;
    timestamp = 1700000001L;
    temperature = Some (-1234);
  } in
  let stream = Bytes.cat (encode_exn first) (encode_exn second) in
  (* Due messaggi, 30 byte totali, divisi in tre frammenti.
     Il secondo frammento completa il primo messaggio e inizia il secondo. *)
  let fragments = [
    Bytes.sub stream 0 5;
    Bytes.sub stream 5 12;
    Bytes.sub stream 17 13;
  ] in
  let decoder = create_decoder () in
  let measurements =
    List.concat_map
      (fun fragment ->
        let measurements, error = feed decoder fragment in
        match error with
        | None -> measurements
        | Some _ -> failwith "Errore nel flusso")
      fragments
  in
  (match finish decoder with
  | Ok () -> ()
  | Error _ -> failwith "Chiusura del flusso non valida");
  if measurements <> [first; second] then
    failwith "Ricostruzione delle misure errata";
  List.iter
    (fun m ->
      let temperature =
        match m.temperature with
        | None -> "assente"
        | Some t -> Printf.sprintf "%d centesimi di grado" t
      in
      Printf.printf "Sensore %d, timestamp %Ld, temperatura %s\n"
        m.sensor_id m.timestamp temperature)
    measurements
