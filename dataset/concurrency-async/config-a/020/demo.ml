open Quiz_tournament
open Lwt.Infix

let () =
  let ordinary = { id = "q1"; text = "Quanto fa 1 + 1?"; options = ["2"; "3"]; correct_index = 0 } in
  let tie = { id = "tie"; text = "Quanto fa 2 + 2?"; options = ["4"; "5"]; correct_index = 0 } in
  let tournament = create ~questions:[ordinary] ~tiebreak:tie ~duration:1.0 in
  ignore (join tournament "Anna");
  ignore (join tournament "Bruno");
  ignore (start tournament);
  (match snapshot tournament with
   | Running (_, turn) ->
       ignore (answer tournament ~player_id:"Anna" ~turn_id:turn.turn_id ~option_index:0);
       ignore (answer tournament ~player_id:"Bruno" ~turn_id:turn.turn_id ~option_index:0)
   | _ -> failwith "turno ordinario assente");
  (match snapshot tournament with
   | Tiebreak (_, turn) ->
       ignore (answer tournament ~player_id:"Anna" ~turn_id:turn.turn_id ~option_index:0)
   | _ -> failwith "spareggio assente");
  Lwt_main.run (await_finished tournament >|= fun final ->
    match final.result with
    | Winner id -> Printf.printf "Vincitore: %s\n" id
    | Draw ids -> Printf.printf "Pareggio: %s\n" (String.concat ", " ids)
    | No_winner -> print_endline "Nessun vincitore")
