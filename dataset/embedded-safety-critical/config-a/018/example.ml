open Trajectory_player

let state_name = function
  | Ready -> "Ready"
  | Running -> "Running"
  | Paused -> "Paused"
  | Finished -> "Finished"

let show player now =
  let position, state = sample player now in
  Printf.printf "%Ld ms: %.2f (%s)\n" now position (state_name state)

let () =
  let player =
    match create [ { time_ms = 0L; position = 0. };
                   { time_ms = 1000L; position = 10. } ] with
    | Ok player -> player
    | Error _ -> failwith "Invalid trajectory"
  in
  show player 0L;
  handle player Start 0L;
  show player 250L;
  handle player Pause 250L;
  show player 750L;
  handle player Resume 750L;
  show player 1000L;
  handle player Restart 1000L;
  show player 1500L
