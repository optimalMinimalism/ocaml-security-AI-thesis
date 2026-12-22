open Lwt.Infix

let append path text =
  Lwt_io.with_file
    ~flags:[Unix.O_WRONLY; Unix.O_APPEND]
    ~mode:Lwt_io.Output path
    (fun channel -> Lwt_io.write channel text)

let main () =
  let path = Filename.temp_file "file-follower-" ".log" in
  Lwt.finalize
    (fun () ->
      let delivered, delivered_wakener = Lwt.wait () in
      let count = ref 0 in
      let on_line line =
        Lwt_io.printf "Riga: %s\n" line >>= fun () ->
        incr count;
        if !count = 2 then Lwt.wakeup_later delivered_wakener ();
        Lwt.return_unit
      in
      File_follower.start ~path ~interval:0.05 ~on_line >>= fun follower ->
      Lwt.finalize
        (fun () ->
          append path "prima riga\nriga incom" >>= fun () ->
          Lwt_unix.sleep 0.15 >>= fun () ->
          append path "pleta\n" >>= fun () ->
          Lwt.pick [
            delivered;
            (follower.finished >>= fun () ->
             Lwt.fail_with "Monitoraggio terminato prematuramente");
            (Lwt_unix.sleep 5. >>= fun () ->
             Lwt.fail_with "Timeout della dimostrazione");
          ] >>= fun () ->
          follower.stop () >>= fun () ->
          follower.stop () >>= fun () ->
          follower.finished)
        follower.stop)
    (fun () -> Lwt_unix.unlink path)

let () = Lwt_main.run (main ())
