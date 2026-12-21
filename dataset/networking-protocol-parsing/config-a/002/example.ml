let print_event (event : Sse.event) =
  Printf.printf "event_type: %s\nlast_event_id: %s\ndata:\n%s\n%!"
    event.event_type event.last_event_id event.data

let () =
  let parser = Sse.create () in
  let fragments = [
    "id: 42\r\nretry: 1500\r\ndata: prima riga\r";
    "\ndata: seconda riga\r\n\r\n";
  ] in
  List.iter
    (fun fragment -> List.iter print_event (Sse.feed parser fragment))
    fragments;
  Sse.finish parser
