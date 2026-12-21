open Thermostat_codec

let unwrap = function
  | Ok value -> value
  | Error error -> failwith (string_of_error error)

let () =
  let first =
    { sensor_id = 42; timestamp = 1700000000L; temperature = Some (-1234) }
  in
  let second =
    { sensor_id = 65535; timestamp = 1700000060L; temperature = None }
  in
  let wire = Bytes.cat (unwrap (encode first)) (unwrap (encode second)) in
  (* Due messaggi di 16 e 14 byte, divisi in tre frammenti:
     il secondo frammento completa il primo e inizia il secondo. *)
  let fragments =
    [ Bytes.sub wire 0 5;
      Bytes.sub wire 5 15;
      Bytes.sub wire 20 (Bytes.length wire - 20) ]
  in
  let decoder = create_decoder () in
  let batches =
    List.map
      (fun fragment ->
        let measurements, error = feed decoder fragment in
        (match error with
         | None -> ()
         | Some error -> failwith (string_of_error error));
        measurements)
      fragments
  in
  unwrap (finish decoder);
  let measurements = List.concat batches in
  assert (measurements = [first; second]);
  List.iter
    (fun m ->
      let temperature =
        match m.temperature with
        | None -> "assente"
        | Some t -> Printf.sprintf "%d centesimi" t
      in
      Printf.printf "sensor_id=%d timestamp=%Ld temperatura=%s\n"
        m.sensor_id m.timestamp temperature)
    measurements
