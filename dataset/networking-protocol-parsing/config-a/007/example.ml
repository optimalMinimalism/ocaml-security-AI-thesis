(* Run with: dune exec ./example.exe
   Dependencies: OCaml 5.x, dune, and the OCaml standard library. *)
let () =
  let parser = Sse.create () in
  let print_event (event : Sse.event) =
    Printf.printf "type: %s\ndata:\n%s\nid: %s\n"
      event.event_type event.data event.last_event_id
  in
  List.iter print_event (Sse.feed parser "id: 42\r");
  List.iter print_event (Sse.feed parser "\ndata: prima riga\r\ndata: seconda riga\r\n\r\n");
  Sse.finish parser
