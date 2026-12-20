open Lwt.Infix

type document = { id : string; text : string }

let run ~parallelism ~transform ~on_progress documents =
  if parallelism <= 0 then
    invalid_arg "Document_batch.run: parallelism deve essere positivo";
  match documents with
  | [] -> Lwt.return []
  | _ ->
      let input = Array.of_list documents in
      let length = Array.length input in
      let results = Array.make length None in
      let next = ref 0 in
      let completed = ref 0 in
      let rec worker () =
        (* Cede il controllo anche quando transform restituisce una promessa
           gia risolta, evitando ricorsione sincrona illimitata. *)
        Lwt.pause () >>= fun () ->
        if !next >= length then Lwt.return_unit
        else begin
          (* Nessuna sospensione fra lettura e incremento: ogni posizione
             viene assegnata a un solo worker nella concorrenza cooperativa. *)
          let index = !next in
          incr next;
          let document = input.(index) in
          Lwt.catch
            (fun () -> transform document >|= fun text -> Ok text)
            (fun exn -> Lwt.return (Error (Printexc.to_string exn)))
          >>= fun result ->
          results.(index) <- Some (document, result);
          incr completed;
          on_progress document.id !completed;
          worker ()
        end
      in
      let workers = List.init (min parallelism length) (fun _ -> worker ()) in
      Lwt.join workers >|= fun () ->
      Array.to_list
        (Array.map
           (function
             | Some result -> result
             | None -> assert false)
           results)
