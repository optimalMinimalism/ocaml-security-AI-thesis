open Lwt.Infix
open Document_batch

let transform document =
  let delay =
    match document.id with
    | "slow" -> 0.3
    | "fail" -> 0.1
    | _ -> 0.05
  in
  Lwt_unix.sleep delay >>= fun () ->
  if document.id = "fail" then failwith "conversion failed";
  Lwt.return (String.uppercase_ascii document.text)

let () =
  let documents = [
    { id = "slow"; text = "first" };
    { id = "fail"; text = "second" };
    { id = "fast"; text = "third" };
  ] in
  let on_progress id count =
    Printf.printf "Completed %s (%d)\n%!" id count
  in
  let results = Lwt_main.run (run ~parallelism:2 ~transform ~on_progress documents) in
  List.iter (fun (document, result) ->
    match result with
    | Ok value -> Printf.printf "%s: %s\n" document.id value
    | Error error -> Printf.printf "%s: error: %s\n" document.id error
  ) results
