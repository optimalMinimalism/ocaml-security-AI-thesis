let () =
  let input = "<34>1 2026-12-21T12:00:00Z host app 123 ID47 [meta@32473 key=\"a\\\"b\"][extra@32473 x=\"yes\"] hello" in
  match Syslog.parse input with
  | Error e -> Printf.eprintf "Errore all'offset %d: %s\n" e.offset e.description
  | Ok m ->
    Printf.printf "PRI=%d facility=%d severity=%d VERSION=%d\n"
      m.priority m.facility m.severity m.version;
    List.iter (fun (element : Syslog.structured_element) ->
      Printf.printf "SD-ID=%s\n" element.id;
      List.iter (fun (p : Syslog.parameter) ->
        Printf.printf "  %s=%S\n" p.name p.value) element.params
    ) m.structured_data;
    match m.msg with
    | None -> print_endline "MSG assente"
    | Some msg -> Printf.printf "MSG=%S BOM=%b\n" msg.text msg.has_utf8_bom
