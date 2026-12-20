open Lwt.Infix
open Document_batch

let transform document =
  let delay =
    match document.text with
    | "lento" -> 0.30
    | "errore" -> 0.05
    | _ -> 0.10
  in
  Lwt_unix.sleep delay >>= fun () ->
  if document.text = "errore" then
    failwith "conversione fallita"
  else
    Lwt.return (String.uppercase_ascii document.text)

let () =
  let documents =
    [
      { id = "ripetuto"; text = "lento" };
      { id = "fallisce"; text = "errore" };
      { id = "ripetuto"; text = "rapido" };
    ]
  in
  let on_progress id completed =
    Printf.printf "Terminato %s: %d/%d\n%!"
      id completed (List.length documents)
  in
  let results =
    Lwt_main.run
      (run ~parallelism:2 ~transform ~on_progress documents)
  in
  Printf.printf "\nRisultati in ordine di ingresso:\n";
  List.iter
    (fun (document, result) ->
      match result with
      | Ok text ->
          Printf.printf "%s (%s): OK %s\n" document.id document.text text
      | Error error ->
          Printf.printf "%s (%s): ERRORE %s\n"
            document.id document.text error)
    results
