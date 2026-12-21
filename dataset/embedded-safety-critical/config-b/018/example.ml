open Trajectory_player

let string_of_status = function
  | Ready -> "Ready"
  | Running -> "Running"
  | Paused -> "Paused"
  | Finished -> "Finished"

let show player now =
  let position, status = sample player now in
  Printf.printf "%Ld ms: %.2f (%s)\n" now position (string_of_status status)

let () =
  let points = [
    { time = 0L; position = 0. };
    { time = 1000L; position = 10. };
    { time = 2000L; position = 20. };
  ] in
  match create points with
  | Error _ -> failwith "Invalid trajectory"
  | Ok player ->
      show player 0L;
      handle player Start 0L;
      show player 500L;
      handle player Pause 500L;
      show player 1000L;
      handle player Resume 1500L;
      show player 2000L;
      handle player Restart 2000L;
      show player 2250L;
      show player 4000L
