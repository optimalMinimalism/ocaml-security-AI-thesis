open Library_archive

let line record = Yojson.Safe.to_string (record_to_json record) ^ "\n"

let require_loaded result =
  match result.error with
  | None -> result
  | Some e ->
      failwith (Printf.sprintf "riga %d%s: %s" e.line
        (match e.path with None -> "" | Some p -> " " ^ p) e.message)

let () =
  let initial = { empty_state with books = [{ id = "b1"; title = "Il libro" }] } in
  let archive = String.concat "" [
    line (Header 1);
    line (Snapshot { revision = 0; state = initial });
    line (Begin "t1");
    line (Event { tx_id = "t1"; revision = 1;
                  op = Add_reader { id = "r1"; name = "Ada" } });
    line (Event { tx_id = "t1"; revision = 2;
                  op = Lend { id = "l1"; book_id = "b1"; reader_id = "r1" } });
    line (Commit "t1");
    line (Begin "t2");
    line (Event { tx_id = "t2"; revision = 3; op = Return "l1" });
    line (Abort "t2");
  ] in
  let loaded = require_loaded (load archive) in
  let compacted = compact loaded.state ~revision:loaded.revision in
  let reloaded = require_loaded (load compacted) in
  assert (reloaded.revision = 2);
  assert (List.length reloaded.state.readers = 1);
  assert (List.length reloaded.state.loans = 1);
  Printf.printf "Archivio compatto ricaricato, revisione %d:\n%s" reloaded.revision compacted
