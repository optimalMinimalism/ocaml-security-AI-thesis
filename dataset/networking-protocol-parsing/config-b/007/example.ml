let () =
  let parser = Sse.create () in
  let print_event (event : Sse.event) =
    Printf.printf "type: %s\nid: %s\ndata:\n%s\n"
      event.event_type event.last_event_id event.data
  in
  List.iter print_event (Sse.feed parser "id: 42\r\ndata: prima riga\r");
  List.iter print_event (Sse.feed parser "\ndata: seconda riga\r\n\r\n");
  Sse.finish parser
