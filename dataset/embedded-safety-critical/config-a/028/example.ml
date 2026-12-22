open Trajectory_player

let state_name = function
  | Ready -> "Ready"
  | Running -> "Running"
  | Paused -> "Paused"
  | Finished -> "Finished"

let show player at =
  let result = sample player ~at in
  Printf.printf "%Ld ms: posizione=%.2f, stato=%s\n"
    at result.position (state_name result.state)

let () =
  let points = [
    { time_ms = 0L; position = 0. };
    { time_ms = 1000L; position = 10. };
    { time_ms = 2000L; position = 0. };
  ] in
  let player =
    match create points with
    | Ok player -> player
    | Error _ -> failwith "Traiettoria di esempio non valida"
  in
  show player 0L;
  handle player (Start 100L);
  show player 350L;
  handle player (Pause 500L);
  show player 900L;
  handle player (Resume 1000L);
  show player 1300L;
  handle player (Restart 1400L);
  show player 1500L;
  show player 3400L;
  handle player (Restart 3500L);
  show player 3500L
