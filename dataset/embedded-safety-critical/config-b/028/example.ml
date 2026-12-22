open Trajectory_player

let state_name = function
  | Ready -> "Ready"
  | Running -> "Running"
  | Paused -> "Paused"
  | Finished -> "Finished"

let show label (r : reference) =
  Printf.printf "%s: posizione=%.2f stato=%s\n"
    label r.position (state_name r.state)

let () =
  let points : point list = [
    { time_ms = 0L; position = 0. };
    { time_ms = 1000L; position = 10. };
    { time_ms = 2000L; position = 0. };
  ] in
  let player = match create points with
    | Ok player -> player
    | Error _ -> failwith "Traiettoria di esempio non valida"
  in
  show "Prima di Start" (sample player 100L);
  show "Start" (handle player (Start 1000L));
  show "Interpolazione" (sample player 1500L);
  show "Pause" (handle player (Pause 1750L));
  show "Durante la pausa" (sample player 2500L);
  show "Resume" (handle player (Resume 3000L));
  show "Dopo la ripresa" (sample player 3250L);
  show "Completamento" (sample player 4250L);
  show "Restart" (handle player (Restart 5000L));
  show "Nuova interpolazione" (sample player 5500L)
