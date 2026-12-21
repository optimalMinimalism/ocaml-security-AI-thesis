open Library_archive

let require_success (result : load_result) =
  match result.error with
  | None -> result
  | Some e ->
      failwith (Printf.sprintf "Riga %d%s: %s" e.line
        (match e.path with None -> "" | Some p -> " " ^ p) e.message)

let () =
  let records = [
    Header 1;
    Snapshot { revision = 0;
      books = [{ id = "b1"; title = "Il nome della rosa" }];
      readers = []; loans = [] };
    Begin "tx1";
    Event { tx_id = "tx1"; revision = 1;
      op = Add_reader { id = "r1"; name = "Anna" } };
    Event { tx_id = "tx1"; revision = 2;
      op = Lend { id = "l1"; book_id = "b1"; reader_id = "r1" } };
    Commit "tx1";
    Begin "tx2";
    Event { tx_id = "tx2"; revision = 3; op = Return "l1" };
    Abort "tx2";
  ] in
  let archive = String.concat "\n"
    (List.map (fun r -> Yojson.Safe.to_string (record_to_json r)) records) ^ "\n" in
  let loaded = require_success (load archive) in
  let compacted = compact loaded.state ~revision:loaded.revision in
  let reloaded = require_success (load compacted) in
  (* La compattazione canonica confronta gli stati indipendentemente
     dall'ordine delle liste interne. *)
  assert (loaded.revision = 2);
  assert (List.length loaded.state.readers = 1);
  assert (List.length loaded.state.loans = 1);
  assert (loaded.warnings = []);
  assert (reloaded.warnings = []);
  assert (compact reloaded.state ~revision:reloaded.revision = compacted);
  Printf.printf "Revisione confermata: %d\nArchivio compatto:\n%s"
    reloaded.revision compacted
