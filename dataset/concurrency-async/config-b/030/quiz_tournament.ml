open Lwt.Infix

module Players = Map.Make (String)

type player_id = string
type turn_id = int

type question = {
  question_id : string;
  text : string;
  options : string list;
  correct_index : int;
}

type player = {
  player_id : player_id;
  score : int;
  active : bool;
}

type public_question = {
  question_id : string;
  text : string;
  options : string list;
}

type public_round = {
  turn_id : turn_id;
  question : public_question;
  participants : player_id list;
  answered : player_id list;
  duration_seconds : float;
  opened_at : float;
  deadline : float;
}

type outcome = Winner of player_id | Draw of player_id list | No_winner

type final_result = {
  ranking : player list;
  outcome : outcome;
}

type phase =
  | Lobby
  | Running of public_round
  | Tiebreak of public_round
  | Finished of final_result

type snapshot = { phase : phase; players : player list }

type command_result =
  | Joined
  | Started
  | Answer_accepted
  | Withdrawn
  | Already_joined
  | Not_in_lobby
  | Not_enough_players
  | Unknown_player
  | Already_withdrawn
  | Wrong_turn
  | Not_admitted
  | Duplicate_answer
  | Invalid_option
  | Tournament_finished

type contestant = {
  c_id : string;
  mutable c_score : int;
  mutable c_active : bool;
}

type round = {
  r_id : turn_id;
  r_question : question;
  r_opened_at : float;
  mutable r_expected : player_id list;
  mutable r_answers : int Players.t;
}

type stage =
  | Waiting
  | Ordinary of round
  | Sudden_death of round
  | Complete of final_result

type t = {
  duration : float;
  tiebreak_question : question;
  mutable remaining : question list;
  mutable contestants : contestant Players.t;
  mutable stage : stage;
  mutable next_turn : int;
  mutable timer : unit Lwt.t option;
  finished : final_result Lwt.t;
  finish_wakener : final_result Lwt.u;
}

let create ~questions ~(tiebreak : question) ~duration =
  let valid_question (q : question) =
    q.options <> [] && q.correct_index >= 0
    && q.correct_index < List.length q.options
  in
  let all = questions @ [tiebreak] in
  let rec unique seen = function
    | [] -> true
    | (q : question) :: rest ->
        if List.mem q.question_id seen then false
        else unique (q.question_id :: seen) rest
  in
  if not (Float.is_finite duration) || duration <= 0. then
    Error "La durata deve essere finita e positiva"
  else if questions = [] then Error "Serve almeno una domanda ordinaria"
  else if not (List.for_all valid_question all) then
    Error "Ogni domanda richiede opzioni non vuote e un indice corretto valido"
  else if not (unique [] all) then
    Error "Gli identificatori delle domande devono essere distinti"
  else
    let finished, finish_wakener = Lwt.wait () in
    Ok {
      duration;
      tiebreak_question = tiebreak;
      remaining = questions;
      contestants = Players.empty;
      stage = Waiting;
      next_turn = 1;
      timer = None;
      finished;
      finish_wakener;
    }

let player_view c =
  { player_id = c.c_id; score = c.c_score; active = c.c_active }

let active_ids t =
  Players.bindings t.contestants
  |> List.filter_map (fun (id, c) -> if c.c_active then Some id else None)

let ranking t =
  Players.bindings t.contestants
  |> List.filter_map (fun (_, c) ->
         if c.c_active then Some (player_view c) else None)
  |> List.sort (fun a b ->
         let by_score = Int.compare b.score a.score in
         if by_score <> 0 then by_score else String.compare a.player_id b.player_id)

let cancel_timer t =
  let old = t.timer in
  t.timer <- None;
  Option.iter Lwt.cancel old

let finish t outcome =
  match t.stage with
  | Complete _ -> ()
  | _ ->
      cancel_timer t;
      let result = { ranking = ranking t; outcome } in
      t.stage <- Complete result;
      Lwt.wakeup_later t.finish_wakener result

let finished_early t =
  match active_ids t with
  | [] -> finish t No_winner; true
  | [id] -> finish t (Winner id); true
  | _ -> false

let current_round t =
  match t.stage with
  | Ordinary r | Sudden_death r -> Some r
  | Waiting | Complete _ -> None

let all_answered r =
  List.for_all (fun id -> Players.mem id r.r_answers) r.r_expected

let rec arm_timer t r =
  let sleeper = Lwt_unix.sleep t.duration in
  t.timer <- Some sleeper;
  Lwt.async (fun () ->
      Lwt.catch
        (fun () ->
          sleeper >>= fun () ->
          (* Una scadenza obsoleta non può chiudere un nuovo turno. *)
          (match current_round t with
           | Some current when current.r_id = r.r_id ->
               t.timer <- None;
               close_round t current
           | _ -> ());
          Lwt.return_unit)
        (function
          | Lwt.Canceled -> Lwt.return_unit
          | exn -> Lwt.fail exn))

and open_round t ~is_tiebreak question participants =
  cancel_timer t;
  let r = {
    r_id = t.next_turn;
    r_question = question;
    r_opened_at = Unix.gettimeofday ();
    r_expected = participants;
    r_answers = Players.empty;
  } in
  t.next_turn <- t.next_turn + 1;
  t.stage <- if is_tiebreak then Sudden_death r else Ordinary r;
  arm_timer t r

and next_ordinary t =
  if not (finished_early t) then
    match t.remaining with
    | question :: rest ->
        t.remaining <- rest;
        open_round t ~is_tiebreak:false question (active_ids t)
    | [] ->
        match ranking t with
        | [] -> finish t No_winner
        | leader :: others ->
            let tied =
              leader.player_id ::
              List.filter_map
                (fun p -> if p.score = leader.score then Some p.player_id else None)
                others
              |> List.sort String.compare
            in
            (match tied with
             | [id] -> finish t (Winner id)
             | _ -> open_round t ~is_tiebreak:true t.tiebreak_question tied)

and close_round t r =
  match t.stage with
  | Ordinary current when current.r_id = r.r_id ->
      cancel_timer t;
      List.iter
        (fun id ->
          match Players.find_opt id r.r_answers with
          | Some answer when answer = r.r_question.correct_index ->
              let c = Players.find id t.contestants in
              if c.c_active then c.c_score <- c.c_score + 1
          | _ -> ())
        r.r_expected;
      next_ordinary t
  | Sudden_death current when current.r_id = r.r_id ->
      cancel_timer t;
      let correct =
        List.filter
          (fun id ->
            Players.find_opt id r.r_answers = Some r.r_question.correct_index)
          r.r_expected
      in
      (match r.r_expected, correct with
       | [], _ -> finish t No_winner
       | [id], _ -> finish t (Winner id)
       | _, [id] -> finish t (Winner id)
       | candidates, _ -> finish t (Draw candidates))
  | _ -> ()

let join t id =
  match t.stage with
  | Complete _ -> Tournament_finished
  | Ordinary _ | Sudden_death _ -> Not_in_lobby
  | Waiting ->
      if Players.mem id t.contestants then Already_joined
      else begin
        let c = { c_id = id; c_score = 0; c_active = true } in
        t.contestants <- Players.add id c t.contestants;
        Joined
      end

let start t =
  match t.stage with
  | Complete _ -> Tournament_finished
  | Ordinary _ | Sudden_death _ -> Not_in_lobby
  | Waiting ->
      if List.length (active_ids t) < 2 then Not_enough_players
      else begin
        next_ordinary t;
        Started
      end

let answer t id ~turn_id ~option_index =
  match t.stage with
  | Complete _ -> Tournament_finished
  | Waiting -> Wrong_turn
  | Ordinary r | Sudden_death r ->
      if turn_id <> r.r_id then Wrong_turn
      else if not (List.mem id r.r_expected) then Not_admitted
      else if Players.mem id r.r_answers then Duplicate_answer
      else if option_index < 0 || option_index >= List.length r.r_question.options then
        Invalid_option
      else begin
        r.r_answers <- Players.add id option_index r.r_answers;
        if all_answered r then close_round t r;
        Answer_accepted
      end

let withdraw t id =
  match t.stage with
  | Complete _ -> Tournament_finished
  | _ ->
      match Players.find_opt id t.contestants with
      | None -> Unknown_player
      | Some c when not c.c_active -> Already_withdrawn
      | Some c ->
          c.c_active <- false;
          (match t.stage with
           | Waiting -> ()
           | Complete _ -> ()
           | Ordinary r ->
               r.r_expected <- List.filter (( <> ) id) r.r_expected;
               r.r_answers <- Players.remove id r.r_answers;
               if not (finished_early t) && all_answered r then close_round t r
           | Sudden_death r ->
               r.r_expected <- List.filter (( <> ) id) r.r_expected;
               r.r_answers <- Players.remove id r.r_answers;
               (* I candidati allo spareggio hanno precedenza sui giocatori
                  attivi che non erano stati ammessi allo spareggio. *)
               (match r.r_expected with
                | [] -> finish t No_winner
                | [candidate] -> finish t (Winner candidate)
                | _ ->
                    if not (finished_early t) && all_answered r then close_round t r));
          Withdrawn

let public_round t r =
  let q = r.r_question in
  {
    turn_id = r.r_id;
    question = { question_id = q.question_id; text = q.text; options = q.options };
    participants = r.r_expected;
    answered = List.map fst (Players.bindings r.r_answers);
    duration_seconds = t.duration;
    opened_at = r.r_opened_at;
    deadline = r.r_opened_at +. t.duration;
  }

let snapshot t =
  let phase =
    match t.stage with
    | Waiting -> Lobby
    | Ordinary r -> Running (public_round t r)
    | Sudden_death r -> Tiebreak (public_round t r)
    | Complete result -> Finished result
  in
  let players =
    List.map (fun (_, c) -> player_view c) (Players.bindings t.contestants)
  in
  { phase; players }

let await_finished t = Lwt.protected t.finished
