open Thermostat_codec

let unwrap = function
  | Ok x -> x
  | Error _ -> failwith "codec error"

let () =
  let first = { sensor_id = 42; timestamp = 123456L; temperature = Some (-125) } in
  let second = { sensor_id = 7; timestamp = 123457L; temperature = None } in
  let stream = Bytes.cat (unwrap (encode first)) (unwrap (encode second)) in
  let fragments = [
    Bytes.sub stream 0 5;
    Bytes.sub stream 5 15;
    Bytes.sub stream 20 (Bytes.length stream - 20)
  ] in
  let decoder = create_decoder () in
  let messages = List.concat_map (fun fragment ->
    match feed decoder fragment with
    | messages, None -> messages
    | _, Some _ -> failwith "invalid stream"
  ) fragments in
  unwrap (finish decoder);
  List.iter (fun m ->
    let temperature = match m.temperature with
      | None -> "absent"
      | Some t -> string_of_int t ^ " centidegrees"
    in
    Printf.printf "sensor=%d timestamp=%Ld temperature=%s\n"
      m.sensor_id m.timestamp temperature
  ) messages
