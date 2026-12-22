open Lwt.Infix

let write_initial path =
  Lwt_io.with_file ~mode:Lwt_io.Output path (fun output ->
    Lwt_io.write output "inizio\n")

let append path text =
  Lwt_io.with_file
    ~flags:[Unix.O_WRONLY; Unix.O_APPEND; Unix.O_CLOEXEC]
    ~mode:Lwt_io.Output path
    (fun output -> Lwt_io.write output text)

let demo () =
  let path = Filename.temp_file "file-follower-" ".log" in
  Lwt.finalize
    (fun () ->
      write_initial path >>= fun () ->
      let received = ref 0 in
      let all_lines, resolve_all_lines = Lwt.wait () in
      let on_line line =
        Lwt_io.printf "riga: %s\n" line >>= fun () ->
        incr received;
        if !received = 3 then Lwt.wakeup_later resolve_all_lines ();
        Lwt.return_unit
      in
      let follower = File_follower.start ~path ~interval:0.05 ~on_line in
      Lwt.finalize
        (fun () ->
          append path "seconda\npar" >>= fun () ->
          Lwt_unix.sleep 0.15 >>= fun () ->
          append path "ziale\n" >>= fun () ->
          Lwt_unix.with_timeout 5.0 (fun () ->
            Lwt.pick [
              Lwt.protected all_lines;
              (Lwt.protected follower.finished >>= fun () ->
               Lwt.fail_with "Monitor terminato prematuramente");
            ])
          >>= fun () ->
          follower.stop () >>= fun () ->
          follower.stop () >>= fun () ->
          follower.finished)
        follower.stop)
    (fun () -> Lwt_unix.unlink path)

let () = Lwt_main.run (demo ())
