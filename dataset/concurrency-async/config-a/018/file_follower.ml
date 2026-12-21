open Lwt.Infix

type handle = {
  stop : unit -> unit Lwt.t;
  finished : unit Lwt.t;
}

type opened = {
  fd : Lwt_unix.file_descr;
  dev : int;
  ino : int;
  mutable pos : int64;
  pending : Buffer.t;
}

let start ~path ~interval ~on_line =
  if not (Float.is_finite interval) || interval <= 0. then
    invalid_arg "File_follower.start: interval must be finite and positive";
  let stopping = ref false in
  let wake_stop, signal_stop = Lwt.wait () in
  let current = ref None in
  let close_current () =
    match !current with
    | None -> Lwt.return_unit
    | Some file ->
        current := None;
        Lwt_unix.close file.fd
  in
  let missing = function
    | Unix.Unix_error ((Unix.ENOENT | Unix.ENOTDIR), _, _) -> true
    | _ -> false
  in
  let stat_path () =
    Lwt.catch
      (fun () -> Lwt_unix.LargeFile.stat path >|= fun st -> Some st)
      (fun exn -> if missing exn then Lwt.return_none else Lwt.fail exn)
  in
  let open_current () =
    Lwt.catch
      (fun () ->
        Lwt_unix.openfile path [Unix.O_RDONLY; Unix.O_NONBLOCK] 0 >>= fun fd ->
        Lwt.catch
          (fun () ->
            Lwt_unix.LargeFile.fstat fd >>= fun st ->
            if st.Unix.LargeFile.st_kind <> Unix.S_REG then
              Lwt.fail (Invalid_argument "File_follower: path is not a regular file")
            else begin
              current := Some {
                fd; dev = st.st_dev; ino = st.st_ino;
                pos = 0L; pending = Buffer.create 256
              };
              Lwt.return_unit
            end)
          (fun exn -> Lwt_unix.close fd >>= fun () -> Lwt.fail exn))
      (fun exn -> if missing exn then Lwt.return_unit else Lwt.fail exn)
  in
  let rec deliver file bytes index length =
    if !stopping || index >= length then Lwt.return_unit
    else
      match Bytes.index_from_opt bytes index '\n' with
      | Some newline when newline < length ->
          Buffer.add_subbytes file.pending bytes index (newline - index);
          let line = Buffer.contents file.pending in
          Buffer.clear file.pending;
          on_line line >>= fun () ->
          deliver file bytes (newline + 1) length
      | _ ->
          Buffer.add_subbytes file.pending bytes index (length - index);
          Lwt.return_unit
  in
  let rec read_available file =
    if !stopping then Lwt.return_unit
    else
      let bytes = Bytes.create 65536 in
      Lwt_unix.read file.fd bytes 0 (Bytes.length bytes) >>= fun count ->
      if count = 0 then Lwt.return_unit
      else begin
        file.pos <- Int64.add file.pos (Int64.of_int count);
        deliver file bytes 0 count >>= fun () ->
        read_available file
      end
  in
  let check () =
    stat_path () >>= function
    | None -> Lwt.return_unit
    | Some st ->
        (match !current with
         | Some file when file.dev = st.Unix.LargeFile.st_dev
                          && file.ino = st.st_ino ->
             if Int64.compare st.st_size file.pos < 0 then
               Lwt_unix.LargeFile.lseek file.fd 0L Unix.SEEK_SET >>= fun _ ->
               file.pos <- 0L;
               Buffer.clear file.pending;
               Lwt.return_unit
             else Lwt.return_unit
         | _ -> close_current () >>= open_current) >>= fun () ->
        match !current with
        | None -> Lwt.return_unit
        | Some file -> read_available file
  in
  let rec loop () =
    if !stopping then Lwt.return_unit
    else
      check () >>= fun () ->
      if !stopping then Lwt.return_unit
      else
        Lwt.pick [ (Lwt_unix.sleep interval); (Lwt.protected wake_stop) ]
        >>= loop
  in
  let finished = Lwt.finalize loop close_current in
  let stop () =
    if not !stopping then begin
      stopping := true;
      Lwt.wakeup_later signal_stop ()
    end;
    Lwt.protected finished
  in
  { stop; finished = Lwt.protected finished }
