open Lwt.Infix
open Export_session

let show_report label report =
  let outcome = match report.outcome with
    | Published reference -> "published: " ^ reference
    | Preparation_failed { id; error } -> "preparation failed for " ^ id ^ ": " ^ error
    | Cancelled -> "cancelled"
    | Publication_failed error -> "publication failed: " ^ error
  in
  Printf.printf "%s: %s\n%!" label outcome

let main () =
  let attempts = Hashtbl.create 2 in
  let prepare item =
    let n = 1 + Option.value ~default:0 (Hashtbl.find_opt attempts item.id) in
    Hashtbl.replace attempts item.id n;
    Lwt_unix.sleep 0.05 >>= fun () ->
    if item.id = "a" && n = 1 then Lwt.fail_with "temporary error"
    else Lwt.return ("artifact:" ^ item.source)
  in
  let publish artifacts =
    Printf.printf "Publishing %d artifacts\n%!" (List.length artifacts);
    Lwt.return "collection-1"
  in
  let first = start ~parallelism:2 ~max_attempts:2 ~retry_delay:0.05
      ~prepare ~publish [{ id = "a"; source = "A" }; { id = "b"; source = "B" }] in
  Lwt_unix.sleep 0.02 >>= fun () ->
  pause first;
  Printf.printf "First session paused\n%!";
  Lwt_unix.sleep 0.15 >>= fun () ->
  resume first;
  await first >>= fun report ->
  show_report "First session" report;
  let slow_prepare item =
    Lwt_unix.sleep 0.1 >|= fun () -> "artifact:" ^ item.source
  in
  let second = start ~parallelism:1 ~max_attempts:1 ~retry_delay:0.
      ~prepare:slow_prepare ~publish [{ id = "c"; source = "C" }; { id = "d"; source = "D" }] in
  Lwt_unix.sleep 0.02 >>= fun () ->
  cancel second;
  await second >|= fun report -> show_report "Second session" report

let () = Lwt_main.run (main ())
