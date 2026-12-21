open Lwt.Infix

type document = { id : string; text : string }

let run ~parallelism ~transform ~on_progress documents =
  if parallelism <= 0 then invalid_arg "Document_batch.run: parallelism must be positive";
  match documents with
  | [] -> Lwt.return []
  | _ ->
      let items = Array.of_list documents in
      let results = Array.make (Array.length items) None in
      let next = ref 0 in
      let completed = ref 0 in
      let rec worker () =
        if !next >= Array.length items then Lwt.return_unit
        else begin
          let index = !next in
          incr next;
          let document = items.(index) in
          Lwt.catch
            (fun () -> transform document >|= fun value -> Ok value)
            (fun exn -> Lwt.return (Error (Printexc.to_string exn)))
          >>= fun result ->
          results.(index) <- Some (document, result);
          incr completed;
          on_progress document.id !completed;
          worker ()
        end
      in
      let worker_count = min parallelism (Array.length items) in
      Lwt.join (List.init worker_count (fun _ -> worker ())) >|= fun () ->
      Array.to_list (Array.map (function Some result -> result | None -> assert false) results)
