open Quiz_tournament

let ordinary = { id = "q1"; text = "2 + 2?"; options = ["4"; "5"]; correct_index = 0 }
let tiebreak = { id = "tb"; text = "Capital of France?"; options = ["Paris"; "Rome"]; correct_index = 0 }

let () =
  let tournament = create ~questions:[ordinary] ~tiebreak ~duration:0.2 in
  assert (join tournament ~player_id:"alice" = Joined);
  assert (join tournament ~player_id:"bob" = Joined);
  assert (start tournament = Started);
  let turn_id = match (snapshot tournament).phase with
    | Running turn -> turn.turn_id
    | _ -> failwith "expected ordinary turn"
  in
  assert (answer tournament ~player_id:"alice" ~turn_id ~option_index:0 = Accepted);
  assert (answer tournament ~player_id:"bob" ~turn_id ~option_index:0 = Accepted);
  let tie_id = match (snapshot tournament).phase with
    | Tiebreak turn -> turn.turn_id
    | _ -> failwith "expected tiebreak"
  in
  assert (answer tournament ~player_id:"alice" ~turn_id:tie_id ~option_index:0 = Accepted);
  (* Bob does not answer: the tiebreak closes on its timer. *)
  let final = Lwt_main.run (await_finished tournament) in
  List.iter (fun s -> Printf.printf "%s: %d\n" s.player_id s.points) final.ranking;
  match final.result with
  | Winner id -> Printf.printf "Winner: %s\n" id
  | Draw ids -> Printf.printf "Draw: %s\n" (String.concat ", " ids)
  | No_winner -> print_endline "No winner"
