open Lwt.Infix

let append path text =
  Lwt_io.with_file ~mode:Lwt_io.Output
    ~flags:[Unix.O_WRONLY; Unix.O_APPEND] path
    (fun out -> Lwt_io.write out text)

let main () =
  let path = Filename.temp_file "file-follower-" ".log" in
  Lwt.finalize
    (fun () ->
      File_follower.start ~path ~interval:0.1
        ~on_line:(fun line -> Lwt_io.printf "Riga: %s\n%!" line)
      >>= fun follower ->
      Lwt.finalize
        (fun () ->
          append path "prima riga\nseconda" >>= fun () ->
          Lwt_unix.sleep 0.3 >>= fun () ->
          append path " riga\n" >>= fun () ->
          Lwt_unix.sleep 0.3)
        follower.stop)
    (fun () -> Lwt_unix.unlink path)

let () = Lwt_main.run (main ())
