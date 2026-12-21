open Lwt.Infix
open Work_plan

let state_name = function
  | Pending -> "Pending" | Ready -> "Ready" | Running n -> Printf.sprintf "Running(%d)" n
  | Waiting_retry (n, e) -> Printf.sprintf "Waiting_retry(%d, %s)" n e
  | Succeeded v -> "Succeeded(" ^ v ^ ")" | Failed e -> "Failed(" ^ e ^ ")"
  | Blocked id -> "Blocked(" ^ id ^ ")" | Cancelled -> "Cancelled"

let report e = Printf.printf "event %d: %s -> %s\n%!" e.sequence e.id (state_name e.state)
let print_summary summaries = List.iter (fun s ->
  Printf.printf "%s: %s; attempts=%d; result=%s; last_error=%s\n%!" s.id (state_name s.state) s.attempts
    (Option.value ~default:"-" s.result) (Option.value ~default:"-" s.last_error)) summaries
let job id dependencies max_attempts run = { id; dependencies; max_attempts; retry_delay_s = 0.05; run }
let delayed result ~attempt:_ ~inputs:_ = Lwt_unix.sleep 0.03 >|= fun () -> result
let get = function Ok h -> h | Error e -> failwith e

let examples () =
  let jobs = [
    job "source" [] 1 (delayed (Ok "base"));
    job "retry" ["source"] 2 (fun ~attempt ~inputs:_ -> Lwt_unix.sleep 0.03 >|= fun () -> if attempt = 1 then Error "temporary" else Ok "recovered");
    job "consumer" ["source"; "retry"] 1 (fun ~attempt:_ ~inputs -> Lwt.return (Ok (String.concat "+" (List.map snd inputs))));
    job "failure" ["source"] 1 (delayed (Error "permanent"));
    job "blocked" ["failure"] 1 (delayed (Ok "unreachable"));
    job "independent" [] 1 (delayed (Ok "independent result"));
  ] in
  let h = get (start ~max_parallel:2 ~on_transition:report jobs) in
  await h >>= fun result ->
  print_endline "First summary:"; print_summary result;
  print_endline "Cancellation example:";
  let slow = job "slow" [] 1 (fun ~attempt:_ ~inputs:_ -> Lwt_unix.sleep 2. >|= fun () -> Ok "late") in
  let h2 = get (start ~max_parallel:1 ~on_transition:report [slow]) in
  Lwt_unix.sleep 0.05 >>= fun () -> cancel h2;
  await h2 >|= fun result -> print_endline "Second summary:"; print_summary result

let () = Lwt_main.run (examples ())
