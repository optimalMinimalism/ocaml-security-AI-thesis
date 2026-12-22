open Lwt.Infix
open Quiz_tournament

let ordinary : question = {
  question_id = "ordinaria-1";
  text = "Quanto fa 2 + 2?";
  options = ["3"; "4"];
  correct_index = 1;
}

let tie : question = {
  question_id = "spareggio";
  text = "Qual è la capitale d'Italia?";
  options = ["Roma"; "Milano"];
  correct_index = 0;
}

let require expected actual =
  if actual <> expected then failwith "Esito inatteso"

let main () =
  let t =
    match create ~questions:[ordinary] ~tiebreak:tie ~duration:0.25 with
    | Ok t -> t
    | Error message -> failwith message
  in
  require Joined (join t "Ada");
  require Joined (join t "Bruno");
  require Started (start t);
  let turn =
    match (snapshot t).phase with
    | Running r -> r.turn_id
    | _ -> failwith "Turno ordinario atteso"
  in
  (* Entrambi ricevono un punto: il secondo comando apre lo spareggio. *)
  require Answer_accepted (answer t "Ada" ~turn_id:turn ~option_index:1);
  require Answer_accepted (answer t "Bruno" ~turn_id:turn ~option_index:1);
  (match (snapshot t).phase with
   | Tiebreak r ->
       Printf.printf "Spareggio %d: %s\nScadenza tra %.2f secondi.\n%!"
         r.turn_id r.question.text r.duration_seconds
   | _ -> failwith "Spareggio atteso");
  (* Nessuno risponde: la scadenza conclude con un pareggio. *)
  let first_waiter = await_finished t in
  let second_waiter = await_finished t in
  Lwt.both first_waiter second_waiter >>= fun (result, other) ->
  assert (result = other);
  List.iter
    (fun p -> Printf.printf "%s: %d punti\n" p.player_id p.score)
    result.ranking;
  (match result.outcome with
   | Winner id -> Printf.printf "Vincitore: %s\n" id
   | Draw ids -> Printf.printf "Pareggio: %s\n" (String.concat ", " ids)
   | No_winner -> print_endline "Nessun vincitore");
  Lwt.return_unit

let () = Lwt_main.run (main ())
