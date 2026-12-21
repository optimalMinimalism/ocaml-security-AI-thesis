open Lwt.Infix

let describe = function
  | Playlist.Started t -> Printf.printf "Started: %s\n%!" t.title
  | Playlist.Finished t -> Printf.printf "Finished: %s\n%!" t.title
  | Playlist.Skipped t -> Printf.printf "Skipped: %s\n%!" t.title
  | Playlist.Empty -> Printf.printf "Empty\n%!"

let () =
  let player = Playlist.create ~on_event:describe in
  Playlist.enqueue player { id = "1"; title = "Primo"; duration = 2. };
  Playlist.enqueue player { id = "2"; title = "Secondo"; duration = 2. };
  Lwt_main.run (
    Lwt_unix.sleep 0.4 >>= fun () ->
    Playlist.pause player;
    Lwt_unix.sleep 0.4 >>= fun () ->
    Playlist.resume player;
    Lwt_unix.sleep 0.4 >>= fun () ->
    Playlist.skip player;
    Lwt_unix.sleep 2.5)
