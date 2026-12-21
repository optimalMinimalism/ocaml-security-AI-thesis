open Library_archive

let encode records =
  String.concat "\n" (List.map (fun r -> Yojson.Safe.to_string (record_to_json r)) records)
  ^ "\n"

let require_ok (result : load_result) =
  match result.error with
  | None -> ()
  | Some e ->
      failwith (Printf.sprintf "Riga %d, %s: %s" e.line
        (Option.value e.path ~default:"JSON") e.message)

let () =
  let records = [
    Header 1;
    Snapshot { revision = 0;
      books = [{ id = "b1"; title = "Il barone rampante" }];
      readers = []; loans = [] };
    Begin "tx1";
    Event { tx_id = "tx1"; revision = 1;
      op = Add_reader { id = "r1"; name = "Ada" } };
    Event { tx_id = "tx1"; revision = 2;
      op = Lend { id = "l1"; book_id = "b1"; reader_id = "r1" } };
    Commit "tx1";
    Begin "tx2";
    Event { tx_id = "tx2"; revision = 3; op = Return "l1" };
    Abort "tx2"
  ] in
  List.iter (fun record ->
    assert (record_of_json (record_to_json record) = Ok record)) records;
  let archive = encode records in
  let loaded = load archive in
  require_ok loaded;
  assert (loaded.revision = 2);
  assert (List.length loaded.state.readers = 1);
  assert (List.length loaded.state.loans = 1);
  let packed = compact loaded.state ~revision:loaded.revision in
  let reloaded = load packed in
  require_ok reloaded;
  assert (compact reloaded.state ~revision:reloaded.revision = packed);
  let unfinished = load (archive ^ encode [
    Begin "tx3";
    Event { tx_id = "tx3"; revision = 3; op = Return "l1" }
  ]) in
  require_ok unfinished;
  assert (List.length unfinished.warnings = 1);
  assert (compact unfinished.state ~revision:unfinished.revision = packed);
  let invalid = load (archive ^ encode [
    Begin "tx4";
    Event { tx_id = "tx4"; revision = 3; op = Return "l1" };
    Event { tx_id = "tx4"; revision = 4; op = Return "l1" }
  ]) in
  assert (Option.is_some invalid.error);
  assert (compact invalid.state ~revision:invalid.revision = packed);
  print_endline "Archivio originale:";
  print_string archive;
  print_endline "Archivio compatto (ricaricato e verificato):";
  print_string packed;
  Printf.printf "Revisione: %d; prestiti attivi: %d\n"
    reloaded.revision (List.length reloaded.state.loans)
