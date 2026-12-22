open Lwt.Infix
open Quiz_tournament

let q id : question = {
  question_id = id; text = id; options = ["si"; "no"]; correct_index = 0;
}

let make ?(duration = 0.03) questions =
  match create ~questions ~tiebreak:(q "tie") ~duration with
  | Ok t -> t
  | Error e -> failwith e

let expect a b = assert (a = b)

let turn t =
  match (snapshot t).phase with
  | Running r | Tiebreak r -> r.turn_id
  | _ -> failwith "Nessun turno aperto"

let enroll t ids =
  List.iter (fun id -> expect Joined (join t id)) ids;
  expect Started (start t)

let send t id choice = answer t id ~turn_id:(turn t) ~option_index:choice

let test_timeout () =
  let t = make [q "ordinary"] in
  expect Not_enough_players (start t);
  enroll t ["a"; "b"];
  expect Already_joined (let lobby = make [q "other"] in
                         ignore (join lobby "x"); join lobby "x");
  let old_turn = turn t in
  expect Invalid_option (send t "a" 99);
  expect Not_admitted (send t "stranger" 0);
  expect Answer_accepted (send t "a" 0);
  expect Duplicate_answer (send t "a" 1);
  expect Answer_accepted (send t "b" 0);
  assert (old_turn <> turn t);
  expect Wrong_turn (answer t "a" ~turn_id:old_turn ~option_index:0);
  let canceled = await_finished t in
  Lwt.cancel canceled;
  let one = await_finished t and two = await_finished t in
  Lwt.both one two >>= fun (a, b) ->
  expect a b;
  expect (Draw ["a"; "b"]) a.outcome;
  expect [1; 1] (List.map (fun p -> p.score) a.ranking);
  expect Tournament_finished (join t "c");
  expect Tournament_finished (start t);
  expect Tournament_finished (withdraw t "a");
  expect Tournament_finished (send_after_finish t old_turn);
  Lwt.return_unit

and send_after_finish t id = answer t "a" ~turn_id:id ~option_index:0

let test_withdrawal () =
  let t = make [q "first"; q "second"] in
  enroll t ["a"; "b"; "c"];
  expect Answer_accepted (send t "a" 0);
  expect Answer_accepted (send t "b" 0);
  expect Answer_accepted (send t "c" 1);
  expect Answer_accepted (send t "a" 0);
  expect Withdrawn (withdraw t "a");
  expect Not_admitted (send t "a" 0);
  expect Answer_accepted (send t "b" 1);
  expect Answer_accepted (send t "c" 1);
  await_finished t >>= fun result ->
  expect (Winner "b") result.outcome;
  expect ["b"; "c"] (List.map (fun p -> p.player_id) result.ranking);
  let a = List.find (fun p -> p.player_id = "a") (snapshot t).players in
  expect 1 a.score;
  expect false a.active;
  Lwt.return_unit

let test_tiebreak_withdrawal () =
  let t = make [q "ordinary"] in
  enroll t ["a"; "b"; "c"];
  expect Answer_accepted (send t "a" 0);
  expect Answer_accepted (send t "b" 0);
  expect Answer_accepted (send t "c" 1);
  expect Not_admitted (send t "c" 0);
  expect Withdrawn (withdraw t "a");
  await_finished t >>= fun result ->
  expect (Winner "b") result.outcome;
  expect ["b"; "c"] (List.map (fun p -> p.player_id) result.ranking);
  Lwt.return_unit

let test_tiebreak_correct () =
  let t = make [q "ordinary"] in
  enroll t ["a"; "b"];
  expect Answer_accepted (send t "a" 1);
  expect Answer_accepted (send t "b" 1);
  expect Answer_accepted (send t "a" 0);
  expect Answer_accepted (send t "b" 1);
  await_finished t >>= fun result ->
  expect (Winner "a") result.outcome;
  expect [0; 0] (List.map (fun p -> p.score) result.ranking);
  Lwt.return_unit

let test_empty_lobby () =
  let t = make [q "ordinary"] in
  expect Joined (join t "a");
  expect Withdrawn (withdraw t "a");
  expect Already_withdrawn (withdraw t "a");
  expect Already_joined (join t "a");
  expect Lobby (snapshot t).phase;
  expect Not_enough_players (start t);
  Lwt.return_unit

let () =
  Lwt_main.run (
    test_empty_lobby () >>= fun () ->
    test_timeout () >>= fun () ->
    test_withdrawal () >>= fun () ->
    test_tiebreak_withdrawal () >>= fun () ->
    test_tiebreak_correct ());
  print_endline "Test superati"
