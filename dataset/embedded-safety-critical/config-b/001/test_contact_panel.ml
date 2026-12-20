open Contact_panel

let unwrap = function Ok x -> x | Error e -> failwith e
let check condition = if not condition then failwith "Test fallito"
let is_error = function Error _ -> true | Ok _ -> false
let sample t at_ms id level =
  unwrap (step t (Sample { at_ms; id; level }))
let advance t at_ms = unwrap (step t (Advance { at_ms }))
let config id debounce_ms = { id; initial_level = false; debounce_ms }

let () =
  check (is_error (create [config "a" 0L]));
  check (is_error (create [config "a" (-1L)]));
  check (is_error (create [config "a" 1L; config "a" 2L]));
  let t = unwrap (create [config "a" 10L]) in
  let t, events = sample t 2L "a" true in
  check (events = []);
  let t, _ = sample t 5L "a" false in
  let t, events = advance t 20L in
  check (events = []);
  let t, _ = sample t 21L "a" true in
  let t, _ = sample t 25L "a" true in
  let t, events = advance t 40L in
  check (events = [{ id = "a"; level = true; at_ms = 31L }]);
  check (is_error (step t (Advance { at_ms = 39L })));
  check (is_error (step t (Advance { at_ms = -1L })));
  check (is_error (step t (Sample { at_ms = 50L; id = "missing"; level = true })));
  check ((snapshot t).at_ms = 40L);
  let t = unwrap (create [config "b" 10L; config "a" 10L]) in
  check (List.map (fun (c : contact_snapshot) -> c.id)
           (snapshot t).contacts = ["a"; "b"]);
  let t, _ = sample t 0L "b" true in
  let t, _ = sample t 0L "a" true in
  let t, events = sample t 10L "a" false in
  check (events = [
    { id = "a"; level = true; at_ms = 10L };
    { id = "b"; level = true; at_ms = 10L }
  ]);
  let _, events = advance t 20L in
  check (events = [{ id = "a"; level = false; at_ms = 20L }]);
  let t = unwrap (create [config "a" 10L]) in
  let t, _ = sample t (Int64.sub Int64.max_int 5L) "a" true in
  let t, events = advance t Int64.max_int in
  check (events = []);
  (match (snapshot t).contacts with
   | [{ pending = Some { due_ms = None; _ }; _ }] -> ()
   | _ -> failwith "Overflow non gestito");
  let t = unwrap (create [config "a" 10L]) in
  let t, _ = sample t (Int64.sub Int64.max_int 10L) "a" true in
  let _, events = advance t Int64.max_int in
  check (events = [{ id = "a"; level = true; at_ms = Int64.max_int }]);
  let empty = unwrap (create []) in
  let _, events = advance empty 100L in
  check (events = []);
  print_endline "Test superati"
