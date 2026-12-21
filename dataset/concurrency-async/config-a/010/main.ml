open Lwt.Infix
open Export_session

let show_report label report =
  let outcome = match report.outcome with
    | Published reference -> "published: " ^ reference
    | Preparation_failed (id, error) -> "preparation failed for " ^ id ^ ": " ^ error
    | Cancelled -> "cancelled"
    | Publication_failed error -> "publication failed: " ^ error
  in
  Printf.printf "%s: %s\n%!" label outcome

let main () =
  let attempts = ref 0 in
  let prepare item =
    incr attempts;
    Lwt_unix.sleep 0.05 >>= fun () ->
    if !attempts = 1 then Lwt.fail_with "temporary error"
    else Lwt.return ("artifact:" ^ item.source)
  in
  let publish artifacts =
    Printf.printf "Publishing %d artifact(s)\n%!" (List.length artifacts);
    Lwt.return "collection-1"
  in
  let first = start ~parallelism:1 ~max_attempts:2 ~retry_delay:0.05
      ~prepare ~publish [{ id = "a"; source = "input" }] in
  Lwt_unix.sleep 0.12 >>= fun () ->
  pause first;
  Printf.printf "First session paused before publication\n%!";
  Lwt_unix.sleep 0.1 >>= fun () ->
  resume first;
  await first >>= fun report ->
  show_report "first" report;
  let second = start ~parallelism:1 ~max_attempts:1 ~retry_delay:0.
      ~prepare:(fun _ -> Lwt_unix.sleep 0.1 >|= fun () -> "artifact")
      ~publish [{ id = "b"; source = "input" }] in
  Lwt_unix.sleep 0.02 >>= fun () ->
  cancel second;
  await second >|= show_report "second"

let () = Lwt_main.run (main ())
