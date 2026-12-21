open Lwt.Infix

let on_event = function
  | Playlist.Started track -> Printf.printf "Started: %s\n%!" track.title
  | Playlist.Finished track -> Printf.printf "Finished: %s\n%!" track.title
  | Playlist.Skipped track -> Printf.printf "Skipped: %s\n%!" track.title
  | Playlist.Empty -> Printf.printf "Empty\n%!"

let show player =
  let state = Playlist.snapshot player in
  let mode = match state.mode with Playing -> "Playing" | Paused -> "Paused" in
  let title = match state.current with None -> "-" | Some t -> t.title in
  Printf.printf "%s | %s | residuo %.2fs | in attesa %d\n%!"
    mode title state.remaining (List.length state.queued)

let demo () =
  let player = Playlist.create ~on_event in
  Playlist.enqueue player { id = "1"; title = "Primo"; duration = 1.0 };
  Playlist.enqueue player { id = "2"; title = "Secondo"; duration = 2.0 };
  Lwt_unix.sleep 0.25 >>= fun () ->
  Playlist.pause player;
  show player;
  Lwt_unix.sleep 0.5 >>= fun () ->
  show player;
  Playlist.resume player;
  Lwt_unix.sleep 1.0 >>= fun () ->
  (* Il primo è terminato; il secondo è stato avviato automaticamente. *)
  show player;
  Playlist.skip player;
  show player;
  Lwt.return_unit

let () = Lwt_main.run (demo ())
