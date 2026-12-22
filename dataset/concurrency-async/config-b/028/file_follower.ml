open Lwt.Infix

 type t = {
  stop : unit -> unit Lwt.t;
  finished : unit Lwt.t;
}

type opened = {
  fd : Lwt_unix.file_descr;
  device : int;
  inode : int;
  mutable position : int64;
  pending : Buffer.t;
}

let absent = function
  | Unix.Unix_error ((Unix.ENOENT | Unix.ENOTDIR), _, _) -> true
  | _ -> false

let optional_path_operation operation =
  Lwt.catch
    (fun () -> operation () >|= fun value -> Some value)
    (fun error -> if absent error then Lwt.return_none else Lwt.fail error)

let start ~path ~interval ~on_line =
  (match classify_float interval with
   | FP_nan | FP_infinite ->
       invalid_arg "File_follower.start: intervallo non finito"
   | FP_normal | FP_subnormal | FP_zero ->
       if interval <= 0. then
         invalid_arg "File_follower.start: intervallo non positivo");
  let stopped = ref false in
  let stop_signal, stop_resolver = Lwt.wait () in
  let current = ref None in
  let bytes = Bytes.create 65536 in

  let close_current () =
    match !current with
    | None -> Lwt.return_unit
    | Some file ->
        current := None;
        Lwt_unix.close file.fd
  in

  let open_current () =
    optional_path_operation (fun () ->
      Lwt_unix.openfile path
        [Unix.O_RDONLY; Unix.O_NONBLOCK; Unix.O_CLOEXEC] 0)
    >>= function
    | None -> Lwt.return_none
    | Some fd ->
        (* Registrare subito il descrittore garantisce la chiusura anche
           se fstat o la verifica del tipo falliscono. *)
        let file = {
          fd;
          device = 0;
          inode = 0;
          position = 0L;
          pending = Buffer.create 256;
        } in
        current := Some file;
        Lwt_unix.LargeFile.fstat fd >>= fun info ->
        if info.Unix.LargeFile.st_kind <> Unix.S_REG then
          Lwt.fail (Invalid_argument
            "File_follower: il percorso non identifica un file regolare")
        else begin
          let file = {
            file with
            device = info.Unix.LargeFile.st_dev;
            inode = info.Unix.LargeFile.st_ino;
          } in
          current := Some file;
          Lwt.return_some (file, info.Unix.LargeFile.st_size)
        end
  in

  let rec deliver file length index fragment_start =
    if !stopped then Lwt.return_unit
    else if index = length then begin
      Buffer.add_subbytes file.pending bytes fragment_start
        (length - fragment_start);
      Lwt.return_unit
    end else if Bytes.get bytes index = '\n' then begin
      Buffer.add_subbytes file.pending bytes fragment_start
        (index - fragment_start);
      let line = Buffer.contents file.pending in
      Buffer.clear file.pending;
      (* Il callback può anche sollevare sincronicamente: la chiamata è
         eseguita all'interno della catena protetta dal finalizzatore. *)
      on_line line >>= fun () ->
      deliver file length (index + 1) (index + 1)
    end else
      deliver file length (index + 1) fragment_start
  in

  let rec read_to file limit =
    if !stopped || Int64.compare file.position limit >= 0 then
      Lwt.return_unit
    else
      let remaining = Int64.sub limit file.position in
      let amount =
        Int64.to_int
          (Int64.min remaining (Int64.of_int (Bytes.length bytes)))
      in
      Lwt_unix.read file.fd bytes 0 amount >>= fun count ->
      if count = 0 then Lwt.return_unit
      else begin
        file.position <- Int64.add file.position (Int64.of_int count);
        deliver file count 0 0 >>= fun () ->
        read_to file limit
      end
  in

  let read_opened = function
    | None -> Lwt.return_unit
    | Some (file, limit) -> read_to file limit
  in

  let poll () =
    optional_path_operation (fun () -> Lwt_unix.LargeFile.stat path)
    >>= function
    | None -> Lwt.return_unit
    | Some info ->
        if !stopped then Lwt.return_unit
        else
          match !current with
          | Some file
            when file.device = info.Unix.LargeFile.st_dev
              && file.inode = info.Unix.LargeFile.st_ino ->
              let size = info.Unix.LargeFile.st_size in
              (if Int64.compare size file.position < 0 then
                 Lwt_unix.LargeFile.lseek file.fd 0L Unix.SEEK_SET
                 >>= fun position ->
                 file.position <- position;
                 Buffer.clear file.pending;
                 Lwt.return_unit
               else Lwt.return_unit)
              >>= fun () ->
              read_to file size
          | None ->
              open_current () >>= read_opened
          | Some _ ->
              close_current () >>= fun () ->
              if !stopped then Lwt.return_unit
              else open_current () >>= read_opened
  in

  let wait_for_poll () =
    (* pick cancella il timer perdente, ma non il segnale condiviso. *)
    Lwt.pick [
      Lwt_unix.sleep interval;
      Lwt.protected stop_signal;
    ]
  in
  let rec loop () =
    if !stopped then Lwt.return_unit
    else
      poll () >>= fun () ->
      if !stopped then Lwt.return_unit
      else wait_for_poll () >>= loop
  in
  let worker =
    Lwt.finalize
      (fun () -> Lwt.pause () >>= loop)
      close_current
  in
  let stop () =
    if not !stopped then begin
      stopped := true;
      Lwt.wakeup_later stop_resolver ()
    end;
    Lwt.protected worker
  in
  { stop; finished = Lwt.protected worker }
