open Lwt.Infix

 type t = {
  stop : unit -> unit Lwt.t;
  finished : unit Lwt.t;
}

type opened = {
  fd : Lwt_unix.file_descr;
  dev : int;
  ino : int;
  mutable position : int64;
}

let ensure_regular path (st : Unix.LargeFile.stats) =
  if st.Unix.LargeFile.st_kind <> Unix.S_REG then
    invalid_arg ("File_follower: file non regolare: " ^ path)

let open_regular path =
  Lwt_unix.openfile path [Unix.O_RDONLY; Unix.O_NONBLOCK] 0 >>= fun fd ->
  Lwt.catch
    (fun () ->
      Lwt_unix.LargeFile.fstat fd >>= fun st ->
      ensure_regular path st;
      Lwt.return {
        fd;
        dev = st.Unix.LargeFile.st_dev;
        ino = st.Unix.LargeFile.st_ino;
        position = 0L;
      })
    (fun exn ->
      Lwt.catch (fun () -> Lwt_unix.close fd) (fun _ -> Lwt.return_unit)
      >>= fun () -> Lwt.fail exn)

let absent = function
  | Unix.Unix_error ((Unix.ENOENT | Unix.ENOTDIR), _, _) -> true
  | _ -> false

let start ~path ~interval ~on_line =
  match classify_float interval with
  | FP_nan | FP_infinite ->
      invalid_arg "File_follower: interval deve essere positivo e finito"
  | _ when interval <= 0. ->
      invalid_arg "File_follower: interval deve essere positivo e finito"
  | _ ->
      open_regular path >>= fun initial ->
      let current = ref (Some initial) in
      let stopped = ref false in
      let stop_signal, stop_wakener = Lwt.wait () in
      let pending = Buffer.create 256 in
      let bytes = Bytes.create 65536 in
      let close_current () =
        match !current with
        | None -> Lwt.return_unit
        | Some file ->
            current := None;
            Lwt_unix.close file.fd
      in
      let same_file file (st : Unix.LargeFile.stats) =
        file.dev = st.Unix.LargeFile.st_dev
        && file.ino = st.Unix.LargeFile.st_ino
      in
      let rec deliver chunk length start =
        if !stopped || start >= length then Lwt.return_unit
        else
          match String.index_from_opt chunk start '\n' with
          | None ->
              Buffer.add_substring pending chunk start (length - start);
              Lwt.return_unit
          | Some ending ->
              Buffer.add_substring pending chunk start (ending - start);
              let line = Buffer.contents pending in
              Buffer.clear pending;
              Lwt.try_bind
                (fun () -> on_line line)
                (fun () -> deliver chunk length (ending + 1))
                Lwt.fail
      in
      let rec read_until file limit =
        if !stopped || Int64.compare file.position limit >= 0 then
          Lwt.return_unit
        else
          let remaining = Int64.sub limit file.position in
          let count =
            Int64.to_int
              (Int64.min remaining (Int64.of_int (Bytes.length bytes)))
          in
          Lwt_unix.read file.fd bytes 0 count >>= fun received ->
          if received = 0 then Lwt.return_unit
          else begin
            file.position <- Int64.add file.position (Int64.of_int received);
            let chunk = Bytes.sub_string bytes 0 received in
            deliver chunk received 0 >>= fun () ->
            read_until file limit
          end
      in
      let inspect file =
        Lwt_unix.LargeFile.fstat file.fd >>= fun st ->
        let size = st.Unix.LargeFile.st_size in
        (if Int64.compare size file.position < 0 then begin
           Buffer.clear pending;
           Lwt_unix.LargeFile.lseek file.fd 0L Unix.SEEK_SET
           >>= fun position ->
           file.position <- position;
           Lwt.return_unit
         end else Lwt.return_unit)
        >>= fun () -> read_until file size
      in
      let reconcile () =
        (* Solo le operazioni sul percorso trattano ENOENT come temporaneo:
           un'eccezione del callback deve sempre raggiungere finished. *)
        Lwt.catch
          (fun () ->
            Lwt_unix.LargeFile.stat path >>= fun st ->
            ensure_regular path st;
            match !current with
            | Some file when same_file file st -> Lwt.return (Some file)
            | _ ->
                open_regular path >>= fun replacement ->
                (* Il descrittore aperto è la fonte dell'identità effettiva,
                   anche se il percorso cambia tra stat e open. *)
                let previous = !current in
                current := Some replacement;
                Buffer.clear pending;
                (match previous with
                 | None -> Lwt.return_unit
                 | Some old -> Lwt_unix.close old.fd)
                >|= fun () -> Some replacement)
          (fun exn ->
            if absent exn then Lwt.return_none else Lwt.fail exn)
        >>= function
        | None -> Lwt.return_unit
        | Some file -> inspect file
      in
      let wait_next () =
        Lwt.pick [
          Lwt_unix.sleep interval;
          Lwt.protected stop_signal;
        ]
      in
      let rec loop () =
        if !stopped then Lwt.return_unit
        else
          reconcile () >>= fun () ->
          if !stopped then Lwt.return_unit
          else wait_next () >>= loop
      in
      let worker =
        Lwt.finalize
          (fun () ->
            (* Conserva l'errore originale anche se close fallisce. *)
            Lwt.catch loop (fun exn ->
              Lwt.catch close_current (fun _ -> Lwt.return_unit)
              >>= fun () -> Lwt.fail exn))
          close_current
      in
      let stop () =
        if not !stopped then begin
          stopped := true;
          Lwt.wakeup_later stop_wakener ()
        end;
        Lwt.protected worker
      in
      Lwt.return { stop; finished = Lwt.protected worker }
