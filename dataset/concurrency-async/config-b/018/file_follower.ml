open Lwt.Infix

type t = {
  stop : unit -> unit Lwt.t;
  finished : unit Lwt.t;
}

type source = {
  fd : Lwt_unix.file_descr;
  dev : int;
  ino : int;
  mutable pos : int;
}

let close_noerr fd =
  Lwt.catch (fun () -> Lwt_unix.close fd) (fun _ -> Lwt.return_unit)

let open_source path =
  Lwt_unix.openfile path [Unix.O_RDONLY; Unix.O_NONBLOCK] 0 >>= fun fd ->
  Lwt.catch
    (fun () ->
      Lwt_unix.fstat fd >>= fun st ->
      if st.Unix.st_kind <> Unix.S_REG then
        Lwt.fail (Invalid_argument "File_follower: il percorso non è un file regolare")
      else
        Lwt.return { fd; dev = st.Unix.st_dev; ino = st.Unix.st_ino; pos = 0 })
    (fun exn -> close_noerr fd >>= fun () -> Lwt.fail exn)

let start ~path ~interval ~on_line =
  if interval <= 0. || Float.is_nan interval || Float.is_infinite interval then
    invalid_arg "File_follower.start: intervallo non valido";
  open_source path >>= fun initial ->
  let current = ref initial in
  let partial = Buffer.create 256 in
  let bytes = Bytes.create 65536 in
  let stopping = ref false in
  let wake_stop, signal_stop = Lwt.wait () in
  let finished, resolve_finished = Lwt.wait () in
  let deliver_chunk count =
    let rec loop start i =
      if !stopping then Lwt.return_unit
      else if i = count then (
        Buffer.add_subbytes partial bytes start (i - start);
        Lwt.return_unit
      ) else if Bytes.get bytes i = '\n' then (
        Buffer.add_subbytes partial bytes start (i - start);
        let line = Buffer.contents partial in
        Buffer.clear partial;
        Lwt.apply on_line line >>= fun () ->
        loop (i + 1) (i + 1)
      ) else loop start (i + 1)
    in
    loop 0 0
  in
  let rec read_available () =
    if !stopping then Lwt.return_unit
    else
      let src = !current in
      Lwt_unix.read src.fd bytes 0 (Bytes.length bytes) >>= fun count ->
      if count = 0 then Lwt.return_unit
      else (
        src.pos <- src.pos + count;
        deliver_chunk count >>= read_available
      )
  in
  let replace_source () =
    Lwt.catch
      (fun () ->
        open_source path >>= fun next ->
        let previous = !current in
        current := next;
        Buffer.clear partial;
        Lwt_unix.close previous.fd)
      (function
        | Unix.Unix_error (Unix.ENOENT, _, _) -> Lwt.return_unit
        | exn -> Lwt.fail exn)
  in
  let check_path () =
    Lwt.catch
      (fun () ->
        Lwt_unix.stat path >>= fun st ->
        let src = !current in
        if st.Unix.st_dev <> src.dev || st.Unix.st_ino <> src.ino then
          replace_source ()
        else if st.Unix.st_size < src.pos then (
          Buffer.clear partial;
          Lwt_unix.lseek src.fd 0 Unix.SEEK_SET >|= fun _ ->
          src.pos <- 0
        ) else Lwt.return_unit)
      (function
        | Unix.Unix_error (Unix.ENOENT, _, _) -> Lwt.return_unit
        | exn -> Lwt.fail exn)
  in
  let rec monitor () =
    if !stopping then Lwt.return_unit
    else
      read_available () >>= fun () ->
      if !stopping then Lwt.return_unit
      else
        Lwt.pick [ (Lwt_unix.sleep interval >|= fun () -> `Tick);
                   (Lwt.protected wake_stop >|= fun () -> `Stop) ] >>= function
        | `Stop -> Lwt.return_unit
        | `Tick ->
            if !stopping then Lwt.return_unit
            else check_path () >>= monitor
  in
  Lwt.async (fun () ->
    Lwt.try_bind
      (fun () -> Lwt.finalize monitor (fun () -> Lwt_unix.close (!current).fd))
      (fun () -> Lwt.wakeup_later resolve_finished (); Lwt.return_unit)
      (fun exn -> Lwt.wakeup_later_exn resolve_finished exn; Lwt.return_unit));
  let stop () =
    if not !stopping then (
      stopping := true;
      Lwt.wakeup_later signal_stop ()
    );
    Lwt.protected finished
  in
  Lwt.return { stop; finished = Lwt.protected finished }
