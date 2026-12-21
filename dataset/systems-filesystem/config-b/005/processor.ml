open Model

type result = { queue : Model.t; selected : string option; copied : bool }

let copy_file source destination =
  let temporary = destination ^ ".tmp" in
  let input = Unix.openfile source [Unix.O_RDONLY] 0 in
  let size = Fun.protect ~finally:(fun () -> Unix.close input) (fun () ->
    if (Unix.fstat input).Unix.st_kind <> Unix.S_REG then
      failwith ("Sorgente non regolare: " ^ source);
    let output = Unix.openfile temporary [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC] 0o600 in
    Fun.protect ~finally:(fun () -> Unix.close output) (fun () ->
      let buffer = Bytes.create 65536 in
      let rec write offset length =
        if length > 0 then begin
          let n = Unix.write output buffer offset length in
          if n = 0 then failwith "Scrittura senza progresso";
          write (offset + n) (length - n)
        end
      in
      let rec loop total =
        let n = Unix.read input buffer 0 (Bytes.length buffer) in
        if n = 0 then total else begin
          write 0 n;
          let next = Int64.add total (Int64.of_int n) in
          if next < total then failwith "Dimensione oltre int64";
          loop next
        end
      in
      let total = loop 0L in
      Unix.fsync output;
      total)) in
  Unix.rename temporary destination;
  Persistence.sync_dir (Filename.dirname destination);
  size

let step root initial =
  let selected = match List.find_opt (fun j -> j.state = Running) initial with
    | Some j -> Some j
    | None -> List.find_opt (fun j -> j.state = Pending && ready initial j) initial
  in
  match selected with
  | None -> { queue = initial; selected = None; copied = false }
  | Some original ->
      let job = { original with state = Running } in
      let queue = replace initial job in
      if original.state <> Running then Persistence.save root queue;
      let persist job =
        let queue = replace queue job in
        Persistence.save root queue;
        queue
      in
      let fail job exn copied =
        let failed = { job with state = Failed; last_error = Some (Printexc.to_string exn) } in
        { queue = persist failed; selected = Some job.id; copied }
      in
      let directory = Persistence.job_dir root job.id in
      let prepare () =
        Persistence.ensure_dir directory;
        Persistence.sync_dir (Filename.dirname directory)
      in
      let index = List.length job.sizes in
      let copied_result =
        try
          prepare ();
          if index = List.length job.sources then Ok (job, false)
          else begin
            let source = List.nth job.sources index in
            let destination = Filename.concat directory (copy_name index) in
            let size = copy_file source destination in
            let total = List.fold_left Int64.add 0L job.sizes in
            if total > Int64.sub Int64.max_int size then failwith "Totale byte oltre int64";
            Ok ({ job with sizes = job.sizes @ [size] }, true)
          end
        with exn -> Error exn
      in
      match copied_result with
      | Error exn -> fail job exn false
      | Ok (progress, copied) ->
          (* Persistenza separata: un errore nel commit non deve essere scambiato
             per un errore di copia o causare un rollback del progresso. *)
          let progress_queue = if copied then persist progress else queue in
          if List.length progress.sizes < List.length progress.sources then
            { queue = progress_queue; selected = Some job.id; copied }
          else
            let publication =
              try
                Persistence.atomic_json (Filename.concat directory "manifest.json")
                  (manifest_json progress);
                Ok ()
              with exn -> Error exn
            in
            match publication with
            | Error exn -> fail progress exn copied
            | Ok () ->
                let completed = { progress with state = Completed; last_error = None } in
                { queue = persist completed; selected = Some job.id; copied }
