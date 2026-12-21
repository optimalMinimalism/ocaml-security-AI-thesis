open Library_archive

let () =
  let initial = { books = [{ id = "b1"; title = "Il libro" }]; readers = []; loans = [] } in
  let records = [
    Header 1;
    Snapshot { revision = 0; state = initial };
    Begin "t1";
    Event { tx_id = "t1"; revision = 1; op = Add_reader { id = "r1"; name = "Ada" } };
    Event { tx_id = "t1"; revision = 2; op = Lend { id = "l1"; book_id = "b1"; reader_id = "r1" } };
    Commit "t1";
    Begin "t2";
    Event { tx_id = "t2"; revision = 3; op = Return "l1" };
    Abort "t2"
  ] in
  let archive = String.concat "\n" (List.map (fun r -> Yojson.Safe.to_string (record_to_json r)) records) ^ "\n" in
  let loaded = load archive in
  match loaded.error with
  | Some e -> failwith (Printf.sprintf "Riga %d: %s" e.line e.message)
  | None ->
      let packed = compact loaded.state ~revision:loaded.revision in
      let reloaded = load packed in
      match reloaded.error with
      | Some e -> failwith (Printf.sprintf "Riga %d: %s" e.line e.message)
      | None ->
          assert (compact reloaded.state ~revision:reloaded.revision = packed);
          Printf.printf "Archivio compatto ricaricato (revisione %d):\n%s" reloaded.revision packed
