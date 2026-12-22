open Quiz_tournament

let require expected actual =
  if expected <> actual then failwith "Esito del comando inatteso"

let main () =
  let ordinary : question = {
    id = "q1"; text = "Quanto fa 2 + 2?";
    options = ["3"; "4"]; correct_index = 1;
  } in
  let decider : question = {
    id = "spareggio"; text = "Qual è la capitale d'Italia?";
    options = ["Roma"; "Milano"]; correct_index = 0;
  } in
  let t = match create ~questions:[ordinary] ~tiebreak:decider
                  ~duration_seconds:0.1 with
    | Ok t -> t
    | Error message -> failwith message
  in
  require Joined (join t "Ada");
  require Joined (join t "Bruno");
  require Started (start t);
  let ordinary_turn = match (snapshot t).phase with
    | Running r -> r.turn_id
    | _ -> failwith "Turno ordinario atteso"
  in
  require Answer_accepted (answer t "Ada" ordinary_turn 1);
  require Answer_accepted (answer t "Bruno" ordinary_turn 1);
  (* Entrambi hanno un punto: lo spareggio si apre immediatamente. *)
  let decider_turn = match (snapshot t).phase with
    | Tiebreak r -> r.turn_id
    | _ -> failwith "Spareggio atteso"
  in
  require Answer_accepted (answer t "Ada" decider_turn 0);
  (* Bruno non risponde: la conclusione avviene soltanto alla scadenza. *)
  let open Lwt.Infix in
  await_finished t >|= fun result ->
  List.iter (fun (s : standing) ->
    Printf.printf "%s: %d punti\n" s.player_id s.points) result.ranking;
  match result.outcome with
  | Winner id -> Printf.printf "Vincitore: %s\n" id
  | Draw ids -> Printf.printf "Pareggio: %s\n" (String.concat ", " ids)
  | No_winner -> Printf.printf "Nessun vincitore\n"

let () = Lwt_main.run (main ())
