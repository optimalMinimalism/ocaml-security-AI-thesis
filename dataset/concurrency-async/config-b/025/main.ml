open Lwt.Infix
open Work_plan

let show_event (event : transition) =
  Printf.printf "#%d %-15s %s -> %s%s\n%!"
    event.sequence event.id
    (string_of_state event.previous) (string_of_state event.current)
    (match event.attempt with None -> "" | Some n -> Printf.sprintf " [tentativo %d]" n)

let show_summary title items =
  Printf.printf "\n%s\n" title;
  List.iter (fun (item : item) ->
    Printf.printf "%s: %s; avviati=%d; risultato=%s; ultimo errore=%s\n"
      item.id (string_of_state item.state) item.attempts
      (match item.result with None -> "-" | Some value -> Printf.sprintf "%S" value)
      (match item.last_error with None -> "-" | Some error -> Printf.sprintf "%S" error)) items;
  flush stdout

let start_or_fail jobs =
  match start ~max_parallel:2 ~on_transition:show_event jobs with
  | Ok handle -> handle
  | Error error -> failwith (string_of_plan_error error)

let job ?(dependencies = []) ?(max_attempts = 1) ?(retry_delay_s = 0.) id run =
  { id; dependencies; max_attempts; retry_delay_s; run }

let first_example () =
  Printf.printf "=== Piano editoriale ===\n%!";
  let jobs = [
    job "sorgente" (fun ~attempt:_ ~inputs:_ ->
      Lwt_unix.sleep 0.02 >|= fun () -> Ok "testo condiviso");
    job ~dependencies:["sorgente"] ~max_attempts:2 ~retry_delay_s:0.03
      "revisione" (fun ~attempt ~inputs ->
        Lwt_unix.sleep 0.01 >|= fun () ->
        if attempt = 1 then Error "servizio temporaneamente indisponibile"
        else Ok ("revisionato: " ^ List.assoc "sorgente" inputs));
    job ~dependencies:["sorgente"] "indice" (fun ~attempt:_ ~inputs ->
      Lwt_unix.sleep 0.01 >|= fun () ->
      Ok ("indice di " ^ List.assoc "sorgente" inputs));
    job ~dependencies:["revisione"; "indice"] "pubblicazione"
      (fun ~attempt:_ ~inputs ->
        Lwt.return (Ok (String.concat " | " (List.map snd inputs))));
    job "errore_definitivo" (fun ~attempt:_ ~inputs:_ ->
      Lwt_unix.sleep 0.01 >|= fun () -> Error "risorsa non disponibile");
    job ~dependencies:["errore_definitivo"] "discendente"
      (fun ~attempt:_ ~inputs:_ -> failwith "Non deve essere eseguito");
    job "indipendente" (fun ~attempt:_ ~inputs:_ ->
      Lwt_unix.sleep 0.02 >|= fun () -> Ok "copertina pronta");
  ] in
  let handle = start_or_fail jobs in
  await handle >>= fun summary ->
  show_summary "Riepilogo" summary;
  await handle >|= fun repeated -> assert (repeated = summary)

let cancellation_example () =
  Printf.printf "\n=== Cancellazione durante una lavorazione ===\n%!";
  let entered, notify_entered = Lwt.wait () in
  let jobs = [
    job "lavorazione_lunga" (fun ~attempt:_ ~inputs:_ ->
      Lwt.wakeup_later notify_entered ();
      Lwt.finalize
        (fun () -> Lwt_unix.sleep 10. >|= fun () -> Ok "non atteso")
        (fun () ->
          Printf.printf "Chiusura della lavorazione...\n%!";
          Lwt_unix.sleep 0.02 >|= fun () ->
          Printf.printf "Chiusura completata.\n%!"));
    job ~dependencies:["lavorazione_lunga"] "successivo"
      (fun ~attempt:_ ~inputs:_ -> Lwt.return (Ok "non atteso"));
  ] in
  let handle = start_or_fail jobs in
  entered >>= fun () ->
  Lwt_unix.sleep 0.02 >>= fun () ->
  Printf.printf "Richiesta cancel; snapshot: %s\n%!"
    (String.concat ", " (List.map (fun (item : item) ->
      item.id ^ "=" ^ string_of_state item.state) (snapshot handle)));
  cancel handle;
  cancel handle;
  await handle >|= fun summary ->
  show_summary "Riepilogo dopo la chiusura di tutte le attività" summary

let () =
  Lwt_main.run (first_example () >>= cancellation_example)
