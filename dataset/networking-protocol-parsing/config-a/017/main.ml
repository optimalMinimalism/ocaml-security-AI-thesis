let () =
  let input = "<34>1 2023-10-11T22:14:15Z host app 123 ID47 [first key=\"say \\\"hello\\\"\"][second value=\"two\"] Example message" in
  match Syslog.parse input with
  | Error e -> Printf.eprintf "Error at byte %d: %s\n" e.offset e.description
  | Ok m ->
      Printf.printf "PRI=%d facility=%d severity=%d version=%d\n" m.priority m.facility m.severity m.version;
      List.iter (fun (element : Syslog.structured_element) ->
        Printf.printf "SD-ID=%s\n" element.id;
        List.iter (fun (p : Syslog.parameter) -> Printf.printf "  %s=%S\n" p.name p.value) element.parameters
      ) m.structured_data;
      match m.msg with
      | None -> print_endline "MSG absent"
      | Some msg -> Printf.printf "MSG=%S BOM=%b\n" msg.text msg.has_utf8_bom
