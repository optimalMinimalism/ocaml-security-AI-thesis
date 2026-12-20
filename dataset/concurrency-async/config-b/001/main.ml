open Lwt.Infix
open Document_batch

let transform document =
  let delay =
    match document.text with
    | "slow" -> 0.30
    | "fail" -> 0.05
    | _ -> 0.10
  in
  Lwt_unix.sleep delay >>= fun () ->
  if document.text = "fail" then
    failwith "conversion failed"
  else
    Lwt.return (String.uppercase_ascii document.text)

let () =
  let documents =
    [ { id = "duplicate"; text = "slow" };
      { id = "broken"; text = "fail" };
      { id = "duplicate"; text = "fast" } ]
  in
  let on_progress id completed =
    Printf.printf "Completed %d/%d: %s\n%!"
      completed (List.length documents) id
  in
  let results =
    Lwt_main.run
      (run ~parallelism:2 ~transform ~on_progress documents)
  in
  List.iter
    (fun (document, result) ->
      match result with
      | Ok text -> Printf.printf "%s (%s): OK %s\n" document.id document.text text
      | Error error ->
          Printf.printf "%s (%s): ERROR %s\n"
            document.id document.text error)
    results
