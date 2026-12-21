open Model

let copy_file source destination =
  let tmp = destination ^ ".tmp" in
  let input = Unix.openfile source [Unix.O_RDONLY] 0 in
  let count = ref 0L in
  Fun.protect ~finally:(fun () -> Unix.close input) (fun () ->
    if (Unix.fstat input).Unix.st_kind <> Unix.S_REG then error "Sorgente non regolare";
    let output = Unix.openfile tmp [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC] 0o600 in
    Fun.protect ~finally:(fun () -> Unix.close output) (fun () ->
      let buffer = Bytes.create 65536 in
      let rec read () =
        try Unix.read input buffer 0 (Bytes.length buffer) with
        | Unix.Unix_error (Unix.EINTR, _, _) -> read () in
      let rec write offset length =
        if length > 0 then (
          let n = try Unix.write output buffer offset length with
            | Unix.Unix_error (Unix.EINTR, _, _) -> 0 in
          if n = 0 then (
            (* Retry EINTR; a zero write on a regular file is an error. *)
            let rec retry () =
              try Unix.write output buffer offset length with
              | Unix.Unix_error (Unix.EINTR, _, _) -> retry () in
            let n = retry () in
            if n = 0 then error "Scrittura senza progresso";
            write (offset + n) (length - n)
          ) else write (offset + n) (length - n)) in
      let rec loop () =
        let n = read () in
        if n <> 0 then (
          let amount = Int64.of_int n in
          if !count > Int64.sub Int64.max_int amount then error "File troppo grande";
          write 0 n;
          count := Int64.add !count amount;
          loop ()) in
      loop ();
      Unix.fsync output));
  Unix.rename tmp destination;
  Persistence.sync_dir (Filename.dirname destination);
  !count

let manifest j =
  let files = List.mapi (fun index (source, size) ->
    `Assoc ["source", `String source; "copy", `String (copy_name index);
            "size", `Intlit (Int64.to_string size)])
    (List.combine j.sources j.sizes) in
  `Assoc ["id", `String j.id;
          "dependencies", `List (List.map (fun x -> `String x) j.dependencies);
          "files", `List files]

let step root initial =
  let selected = match List.find_opt (fun j -> j.state = Running) initial with
    | Some j -> Some j
    | None -> List.find_opt (fun j -> j.state = Pending && ready initial j) initial in
  match selected with
  | None -> initial, None
  | Some original ->
      let current = ref initial in
      let persist j =
        let next = replace !current j in
        Persistence.save root next;
        current := next in
      let j = { original with state = Running } in
      (* La selezione è pubblicata prima di qualsiasi operazione sui file. *)
      persist j;
      let failure = ref None in
      let progressed = ref j in
      (try
         Persistence.ensure_job_dir root j.id;
         let index = List.length j.sizes in
         if index < List.length j.sources then (
           let source = List.nth j.sources index in
           let destination = Filename.concat (Persistence.job_dir root j.id) (copy_name index) in
           let size = copy_file source destination in
           let sum = List.fold_left Int64.add 0L j.sizes in
           if size > Int64.sub Int64.max_int sum then error "Overflow del totale dei byte";
           progressed := { j with sizes = j.sizes @ [size] }
         )
       with exn -> failure := Some (Printexc.to_string exn));
      (match !failure with
       | Some message -> persist { j with state = Failed; last_error = Some message }
       | None ->
           (* Un errore nel commit non deve essere trasformato in un secondo commit
              basato su una versione che potrebbe essere già stata rinominata. *)
           if List.length (!progressed).sizes <> List.length j.sizes then persist !progressed;
           if List.length (!progressed).sizes = List.length j.sources then (
             let publication_error =
               try
                 Persistence.atomic_json
                   (Filename.concat (Persistence.job_dir root j.id) "manifest.json")
                   (manifest !progressed);
                 None
               with exn -> Some (Printexc.to_string exn) in
             match publication_error with
             | Some message -> persist { !progressed with state = Failed; last_error = Some message }
             | None -> persist { !progressed with state = Completed; last_error = None }
           ));
      !current, Some j.id
