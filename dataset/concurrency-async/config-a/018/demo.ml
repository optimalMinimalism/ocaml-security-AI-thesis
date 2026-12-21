open Lwt.Infix

let append path text =
  Lwt_unix.openfile path [Unix.O_WRONLY; Unix.O_APPEND] 0 >>= fun fd ->
  Lwt.finalize
    (fun () ->
      let bytes = Bytes.of_string text in
      let rec write offset =
        if offset = Bytes.length bytes then Lwt.return_unit
        else
          Lwt_unix.write fd bytes offset (Bytes.length bytes - offset)
          >>= fun n ->
          if n = 0 then Lwt.fail (Failure "write returned zero")
          else write (offset + n)
      in
      write 0)
    (fun () -> Lwt_unix.close fd)

let main () =
  let path = Filename.temp_file "file-follower-" ".log" in
  let follower =
    File_follower.start ~path ~interval:0.1
      ~on_line:(fun line -> Lwt_io.printf "Riga: %s\n%!" line)
  in
  Lwt.finalize
    (fun () ->
      append path "prima riga\nseconda" >>= fun () ->
      Lwt_unix.sleep 0.3 >>= fun () ->
      append path " riga\n" >>= fun () ->
      Lwt_unix.sleep 0.3 >>= fun () ->
      follower.stop ())
    (fun () ->
      Lwt.finalize follower.stop (fun () -> Lwt_unix.unlink path))

let () = Lwt_main.run (main ())
