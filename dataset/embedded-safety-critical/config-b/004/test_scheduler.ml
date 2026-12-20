open Bus_scheduler

let apply s c =
  match step s c with
  | Ok result -> result
  | Error _ -> failwith "errore inatteso"

let submit s at id priority release duration deadline =
  apply s (Submit { at; request = { id; priority; release; duration; deadline } })

let () =
  let s, _ = submit (create ()) 0L "a" 5 0L 10L 20L in
  let s, _ = submit s 0L "b" 0 1L 3L 5L in
  let s, _ = submit s 0L "low" 5 10L 1L 30L in
  let s, _ = submit s 0L "high" 0 10L 1L 30L in
  let s, _ = submit s 0L "cancel" 0 20L 1L 30L in
  let s, out = apply s (Cancel { at = 2L; id = "cancel" }) in
  assert (out.cancelled = Some true);
  assert (out.events = [Cancelled ("cancel", 2L)]);
  let s, out = apply s (Advance 12L) in
  assert (out.events = [Expired ("b", 3L); Completed ("a", 10L);
                        Started ("high", 10L); Completed ("high", 11L);
                        Started ("low", 11L); Completed ("low", 12L)]);
  let _, out = apply s (Cancel { at = 12L; id = "a" }) in
  assert (out.cancelled = Some false);
  assert (match step s (Advance 11L) with Error (Regressive_time _) -> true | _ -> false);
  assert (match step s (Submit { at = 12L; request =
    { id = "a"; priority = 0; release = 12L; duration = 1L; deadline = 20L } })
    with Error (Reused_identifier "a") -> true | _ -> false);
  let s, _ = submit (create ()) 0L "busy" 0 0L 5L 5L in
  let s, _ = submit s 0L "first" 0 1L 1L 5L in
  let s, _ = submit s 0L "second" 0 1L 1L 5L in
  let _, out = apply s (Advance 5L) in
  assert (out.events = [Completed ("busy", 5L); Expired ("first", 5L);
                        Expired ("second", 5L)]);
  let s, out = submit (create ()) 0L "impossible" 0 0L 1L (-1L) in
  assert (out.events = [Expired ("impossible", 0L)]);
  let _, out = submit s 0L "edge" 0 Int64.max_int 1L Int64.max_int
    |> fun result -> result in
  ignore out
