open Lwt.Infix

let print_event = function
  | Playlist.Started track -> Printf.printf "Started: %s\n%!" track.title
  | Playlist.Finished track -> Printf.printf "Finished: %s\n%!" track.title
  | Playlist.Skipped track -> Printf.printf "Skipped: %s\n%!" track.title
  | Playlist.Empty -> Printf.printf "Empty\n%!"

let () =
  let player = Playlist.create ~on_event:print_event in
  Playlist.enqueue player { id = "1"; title = "Primo"; duration = 1.0 };
  Playlist.enqueue player { id = "2"; title = "Secondo"; duration = 3.0 };
  Lwt_main.run (
    Lwt_unix.sleep 0.2 >>= fun () ->
    Playlist.pause player;
    Printf.printf "Paused\n%!";
    Lwt_unix.sleep 0.2 >>= fun () ->
    Playlist.resume player;
    Printf.printf "Resumed\n%!";
    Lwt_unix.sleep 1.0 >>= fun () ->
    Playlist.skip player;
    Lwt.return_unit
  )
