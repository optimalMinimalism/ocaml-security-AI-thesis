open Lwt.Infix
open Export_session

let phase_name = function
  | Preparing -> "Preparing" | Paused -> "Paused" | Stopping -> "Stopping"
  | Publishing -> "Publishing" | Finished -> "Finished"

let print_report label report =
  let outcome = match report.outcome with
    | Publication_succeeded -> "pubblicazione riuscita"
    | Preparation_failed (id, error) -> "preparazione fallita: " ^ id ^ ": " ^ error
    | Cancelled -> "annullamento"
    | Publication_failed error -> "pubblicazione fallita: " ^ error
  in
  Printf.printf "%s: %s\n%!" label outcome

let first () =
  let attempts = Hashtbl.create 2 in
  let prepare item =
    let n = 1 + Option.value ~default:0 (Hashtbl.find_opt attempts item.id) in
    Hashtbl.replace attempts item.id n;
    Lwt_unix.sleep 0.02 >>= fun () ->
    if item.id = "a" && n = 1 then Lwt.fail (Failure "errore transitorio")
    else Lwt.return ("artefatto:" ^ item.source)
  in
  let publish pairs =
    Printf.printf "Pubblicazione di %d elementi\n%!" (List.length pairs);
    Lwt.return "collection:1"
  in
  let session = start ~parallelism:2 ~max_attempts:2 ~retry_delay:0.02
      ~prepare ~publish
      [{ id = "a"; source = "uno" }; { id = "b"; source = "due" }] in
  (* Pause immediately: admitted preparations finish, but the retry cannot
     start until resume. Its delay expires while the session is paused. *)
  pause session;
  Printf.printf "Prima sessione: %s\n%!" (phase_name (snapshot session).phase);
  Lwt_unix.sleep 0.08 >>= fun () ->
  resume session;
  await session >|= print_report "Prima sessione"

let second () =
  let prepare item =
    Lwt_unix.sleep 0.05 >|= fun () -> "artefatto:" ^ item.source
  in
  let publish _ = Lwt.fail (Failure "non deve essere chiamato") in
  let session = start ~parallelism:1 ~max_attempts:2 ~retry_delay:0.01
      ~prepare ~publish
      [{ id = "x"; source = "tre" }; { id = "y"; source = "quattro" }] in
  Lwt_unix.sleep 0.01 >>= fun () ->
  cancel session;
  Printf.printf "Seconda sessione: %s\n%!" (phase_name (snapshot session).phase);
  await session >|= print_report "Seconda sessione"

let () = Lwt_main.run (first () >>= second)
