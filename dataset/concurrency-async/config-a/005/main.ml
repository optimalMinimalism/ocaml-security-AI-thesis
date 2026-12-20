open Lwt.Infix
open Export_session

let print_report label (report : report) =
  let outcome =
    match report.outcome with
    | Publication_succeeded -> "pubblicazione riuscita"
    | Preparation_failed { id; error } -> "preparazione fallita: " ^ id ^ ": " ^ error
    | Cancelled -> "annullamento"
    | Publication_failed error -> "pubblicazione fallita: " ^ error
  in
  Printf.printf "%s: %s\n%!" label outcome;
  Option.iter (Printf.printf "Riferimento: %s\n%!") report.published_reference;
  List.iter
    (fun (entry : item_snapshot) ->
      let state = match entry.state with
        | Pending -> "Pending"
        | Running { attempt } -> Printf.sprintf "Running(%d)" attempt
        | Waiting_retry { attempts; last_error } ->
            Printf.sprintf "Waiting_retry(%d, %s)" attempts last_error
        | Ready artifact -> "Ready(" ^ artifact ^ ")"
        | Failed error -> "Failed(" ^ error ^ ")"
        | Skipped -> "Skipped"
      in
      Printf.printf "  %s: %s\n%!" entry.item.id state)
    report.items

let retry_and_pause () =
  let attempts = ref 0 in
  let prepared, prepared_wakener = Lwt.wait () in
  let prepare item =
    incr attempts;
    if !attempts = 1 then Lwt.fail (Failure "errore temporaneo")
    else
      Lwt_unix.sleep 0.02 >|= fun () ->
      Lwt.wakeup_later prepared_wakener ();
      "artifact:" ^ item.source
  in
  let publish artifacts =
    Printf.printf "Pubblicazione di %d elementi\n%!" (List.length artifacts);
    Lwt.return "collection://example"
  in
  let session = start ~parallelism:1 ~max_attempts:2 ~retry_delay:0.02
      ~prepare ~publish [{ id = "a"; source = "alpha" }] in
  (* The failed first attempt is already waiting for retry. The timer keeps
     running while paused; resuming starts the second attempt. *)
  pause session;
  Lwt_unix.sleep 0.04 >>= fun () ->
  resume session;
  (* Pause with the second attempt running, before it can finish. *)
  pause session;
  prepared >>= fun () ->
  let view = snapshot session in
  assert (view.phase = Paused);
  assert (List.for_all
    (fun (e : item_snapshot) -> match e.state with Ready _ -> true | _ -> false)
    view.items);
  Printf.printf "Tutti pronti; pubblicazione sospesa dalla pausa\n%!";
  resume session;
  await session >|= print_report "Prima sessione"

let cancelled_during_prepare () =
  let started, started_wakener = Lwt.wait () in
  let prepare item =
    Lwt.wakeup_later started_wakener ();
    Lwt_unix.sleep 0.03 >|= fun () -> "artifact:" ^ item.source
  in
  let publish _ = failwith "questa sessione non deve pubblicare" in
  let session = start ~parallelism:1 ~max_attempts:2 ~retry_delay:0.01
      ~prepare ~publish
      [{ id = "b"; source = "beta" }; { id = "c"; source = "gamma" }] in
  started >>= fun () ->
  cancel session;
  cancel session;
  assert ((snapshot session).phase = Stopping);
  await session >|= fun report ->
  (* b finishes successfully; c never starts and becomes Skipped. *)
  print_report "Seconda sessione" report

let () =
  Lwt_main.run (retry_and_pause () >>= cancelled_during_prepare)
