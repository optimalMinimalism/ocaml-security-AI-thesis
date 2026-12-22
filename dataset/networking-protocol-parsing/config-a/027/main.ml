let example =
  "<165>1 2026-12-22T10:15:30Z host.example archiviatore 123 ID47 " ^
  "[example@32473 note=\"una \\\"citazione\\\"\"][meta@32473 source=\"demo\"] " ^
  "\239\187\191Messaggio di esempio"

let show_optional = function None -> "-" | Some value -> value

let () =
  let input = if Array.length Sys.argv > 1 then Sys.argv.(1) else example in
  match Syslog.parse input with
  | Error error ->
      Printf.eprintf "Errore al byte %d: %s\n" error.offset error.description;
      exit 1
  | Ok message ->
      Printf.printf "PRI=%d facility=%d severity=%d version=%d\n"
        message.priority message.facility message.severity message.version;
      Printf.printf "timestamp=%s hostname=%s app-name=%s procid=%s msgid=%s\n"
        (show_optional message.timestamp) (show_optional message.hostname)
        (show_optional message.app_name) (show_optional message.procid)
        (show_optional message.msgid);
      List.iter (fun (element : Syslog.structured_element) ->
        Printf.printf "SD-ID=%s\n" element.id;
        List.iter (fun (parameter : Syslog.parameter) ->
          Printf.printf "  %s=%S\n" parameter.name parameter.value
        ) element.parameters
      ) message.structured_data;
      match message.msg with
      | None -> print_endline "MSG assente"
      | Some msg ->
          Printf.printf "MSG=%S BOM-UTF-8=%b\n" msg.text msg.has_utf8_bom
