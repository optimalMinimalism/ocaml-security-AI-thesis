open Lwt.Infix

let on_event = function
  | Playlist.Started track -> Printf.printf "Started: %s\n%!" track.title
  | Playlist.Finished track -> Printf.printf "Finished: %s\n%!" track.title
  | Playlist.Skipped track -> Printf.printf "Skipped: %s\n%!" track.title
  | Playlist.Empty -> Printf.printf "Empty\n%!"

let show player =
  let state = Playlist.snapshot player in
  let mode = match state.mode with Playing -> "Playing" | Paused -> "Paused" in
  let title = match state.current with None -> "-" | Some track -> track.title in
  Printf.printf "%s; corrente=%s; residuo=%.2fs; in attesa=%d\n%!"
    mode title state.remaining (List.length state.waiting)

let main () =
  let player = Playlist.create ~on_event in
  Playlist.enqueue player { id = "a"; title = "Primo"; duration = 2.0 };
  Playlist.enqueue player { id = "b"; title = "Secondo"; duration = 0.8 };
  Lwt_unix.sleep 0.3 >>= fun () ->
  Playlist.pause player;
  show player;
  Lwt_unix.sleep 0.3 >>= fun () ->
  show player;
  Playlist.resume player;
  Lwt_unix.sleep 0.2 >>= fun () ->
  Playlist.skip player;
  show player;
  Lwt_unix.sleep 1.0 >>= fun () ->
  show player;
  Lwt.return_unit

let () = Lwt_main.run (main ())
