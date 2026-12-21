open Lwt.Infix
open Work_plan

let event (e : transition) =
  Printf.printf "#%02d %-14s %s -> %s\n%!"
    e.sequence e.id (string_of_state e.previous) (string_of_state e.current)

let summary entries =
  List.iter (fun (e : entry) ->
    let optional = function None -> "-" | Some s -> Printf.sprintf "%S" s in
    Printf.printf "%s: %s; tentativi=%d; risultato=%s; ultimo_errore=%s\n%!"
      e.id (string_of_state e.state) e.attempts_started
      (optional e.result) (optional e.last_error)
  ) entries

let job ?(dependencies = []) ?(max_attempts = 1) ?(retry_delay_s = 0.) id run =
  { id; dependencies; max_attempts; retry_delay_s; run }

let start_or_fail plan =
  match start ~max_parallel:2 ~on_transition:event plan with
  | Ok handle -> handle
  | Error error -> failwith (string_of_plan_error error)

let first_example () =
  Printf.printf "\nEsempio: dipendenze, retry e fallimento\n%!";
  let plan = [
    job "sorgente" (fun ~attempt:_ ~inputs:_ ->
      Lwt_unix.sleep 0.02 >|= fun () -> Ok "testo");
    job ~dependencies:["sorgente"] ~max_attempts:2 ~retry_delay_s:0.03
      "revisione" (fun ~attempt ~inputs ->
        Lwt_unix.sleep 0.01 >|= fun () ->
        if attempt = 1 then Error "servizio temporaneamente indisponibile"
        else Ok (List.assoc "sorgente" inputs ^ " revisionato"));
    job ~dependencies:["sorgente"] "indice" (fun ~attempt:_ ~inputs ->
      Lwt_unix.sleep 0.01 >|= fun () ->
      Ok ("indice di " ^ List.assoc "sorgente" inputs));
    job ~dependencies:["revisione"; "indice"] "pubblicazione"
      (fun ~attempt:_ ~inputs ->
        Lwt.return (Ok (String.concat " | " (List.map snd inputs))));
    job ~max_attempts:2 ~retry_delay_s:0.02 "errore" (fun ~attempt:_ ~inputs:_ ->
      Lwt_unix.sleep 0.01 >|= fun () -> Error "risorsa assente");
    job ~dependencies:["errore"] "discendente" (fun ~attempt:_ ~inputs:_ ->
      Lwt.return (Ok "non deve essere eseguito"));
    job "indipendente" (fun ~attempt:_ ~inputs:_ ->
      Lwt_unix.sleep 0.04 >|= fun () -> Ok "copertina pronta");
  ] in
  let handle = start_or_fail plan in
  await handle >>= fun entries ->
  Printf.printf "Riepilogo:\n%!";
  summary entries;
  (* A second await observes the same immutable summary. *)
  await handle >|= fun again -> assert (entries = again)

let cancellation_example () =
  Printf.printf "\nEsempio: cancellazione durante una lavorazione\n%!";
  let entered, notify_entered = Lwt.wait () in
  let cleaned = ref false in
  let plan = [
    job "lavorazione" (fun ~attempt:_ ~inputs:_ ->
      Lwt.finalize
        (fun () ->
          Lwt.wakeup_later notify_entered ();
          Lwt_unix.sleep 10. >|= fun () -> Ok "troppo tardi")
        (fun () ->
          Lwt_unix.sleep 0.02 >|= fun () ->
          cleaned := true;
          Printf.printf "Chiusura della lavorazione completata\n%!"));
    job ~dependencies:["lavorazione"] "successivo"
      (fun ~attempt:_ ~inputs:_ -> Lwt.return (Ok "non eseguito"));
  ] in
  let handle = start_or_fail plan in
  entered >>= fun () ->
  Lwt_unix.sleep 0.02 >>= fun () ->
  cancel handle;
  cancel handle;
  Printf.printf "Snapshot dopo cancel:\n%!";
  summary (snapshot handle);
  await handle >|= fun entries ->
  assert !cleaned;
  Printf.printf "Riepilogo dopo la chiusura:\n%!";
  summary entries

let () =
  Lwt_main.run (first_example () >>= cancellation_example)
