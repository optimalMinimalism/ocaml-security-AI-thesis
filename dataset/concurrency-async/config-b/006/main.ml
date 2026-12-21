open Lwt.Infix
open Document_batch

let documents = [
  { id = "first"; text = "hello" };
  { id = "second"; text = "fail" };
  { id = "third"; text = "world" };
]

let transform document =
  let delay = match document.id with
    | "first" -> 0.3
    | "second" -> 0.1
    | _ -> 0.05
  in
  Lwt_unix.sleep delay >|= fun () ->
  if document.text = "fail" then failwith "conversion failed";
  String.uppercase_ascii document.text

let () =
  let results = Lwt_main.run
    (run ~parallelism:2 ~transform
       ~on_progress:(fun id count ->
         Printf.printf "Completed %s (%d total)\n%!" id count)
       documents)
  in
  List.iter (fun (document, result) ->
    match result with
    | Ok value -> Printf.printf "%s: %s\n" document.id value
    | Error message -> Printf.printf "%s: error: %s\n" document.id message
  ) results
