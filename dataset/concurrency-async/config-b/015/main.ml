open Lwt.Infix
open Work_plan

let state_name = function
  | Pending -> "Pending" | Ready -> "Ready"
  | Running n -> Printf.sprintf "Running(%d)" n
  | Waiting_retry { attempt; error } -> Printf.sprintf "Waiting_retry(%d,%s)" attempt error
  | Succeeded value -> Printf.sprintf "Succeeded(%s)" value
  | Failed error -> Printf.sprintf "Failed(%s)" error
  | Blocked { cause } -> Printf.sprintf "Blocked(%s)" cause
  | Cancelled -> "Cancelled"

let event e =
  Printf.printf "#%d %s: %s -> %s%s\n%!" e.sequence e.job_id
    (state_name e.previous) (state_name e.current)
    (match e.attempt with None -> "" | Some n -> Printf.sprintf " [attempt %d]" n)

let show_summary entries =
  print_endline "Summary:";
  List.iter (fun e ->
    Printf.printf "  %s: %s; attempts=%d; result=%s; last_error=%s\n%!"
      e.id (state_name e.state) e.attempts_started
      (Option.value ~default:"-" e.result)
      (Option.value ~default:"-" e.last_error)
  ) entries

let job ?(deps=[]) ?(attempts=1) ?(delay=0.05) id run =
  { id; dependencies = deps; max_attempts = attempts; retry_delay_s = delay; run }

let delayed value ~attempt:_ ~inputs:_ =
  Lwt_unix.sleep 0.02 >|= fun () -> value

let get_handle = function Ok h -> h | Error e -> failwith e

let examples () =
  print_endline "Example 1: dependencies, retry and failure";
  let jobs = [
    job "shared" (delayed (Ok "source"));
    job ~deps:["shared"] ~attempts:2 "retry" (fun ~attempt ~inputs ->
      Lwt_unix.sleep 0.02 >|= fun () ->
      if attempt = 1 then Error "temporary" else Ok (List.assoc "shared" inputs ^ "+retry"));
    job ~deps:["shared"] "failure" (delayed (Error "permanent"));
    job ~deps:["failure"] "blocked" (delayed (Ok "unreachable"));
    job "independent" (delayed (Ok "independent result"));
  ] in
  let h = get_handle (start ~max_parallel:2 ~on_transition:event jobs) in
  await h >>= fun summary ->
  show_summary summary;
  print_endline "\nExample 2: cancellation during a callback";
  let long ~attempt:_ ~inputs:_ =
    Lwt.finalize
      (fun () -> Lwt_unix.sleep 5. >|= fun () -> Ok "late")
      (fun () -> print_endline "  callback cleanup"; Lwt.return_unit)
  in
  let h2 = get_handle (start ~max_parallel:1 ~on_transition:event [job "long" long]) in
  Lwt_unix.sleep 0.05 >>= fun () ->
  cancel h2;
  await h2 >|= show_summary

let () = Lwt_main.run (examples ())
