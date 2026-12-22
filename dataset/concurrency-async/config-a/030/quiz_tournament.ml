type player_id = string
type turn_id = int

type question = {
  id : string;
  text : string;
  options : string list;
  correct_index : int;
}

type player = { id : player_id; points : int; active : bool }
type standing = { player_id : player_id; points : int }
type outcome = Winner of player_id | Draw of player_id list | No_winner
type final_result = { ranking : standing list; outcome : outcome }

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
  deadline_unix : float;
}

type phase =
  | Lobby
  | Running of public_round
  | Tiebreak of public_round
  | Finished of final_result

type snapshot = { phase : phase; players : player list }

type command_result =
  | Joined | Started | Answer_accepted | Withdrawn
  | Already_joined | Unknown_player | Already_withdrawn
  | Not_in_lobby | Not_enough_players | No_open_round
  | Wrong_turn | Not_eligible | Duplicate_answer | Invalid_option
  | Tournament_finished

type round_kind = Ordinary | Decider

type round = {
  number : turn_id;
  source : question;
  kind : round_kind;
  mutable eligible : player_id list;
  mutable answers : (player_id * int) list;
  deadline : float;
}

type internal_phase = Waiting | Open of round | Done of final_result

type t = {
  mutable state : internal_phase;
  mutable roster : player list;
  mutable remaining : question list;
  decider : question;
  duration : float;
  mutable next_turn : int;
  finished : final_result Lwt.t;
  resolver : final_result Lwt.u;
}

let create ~(questions : question list) ~(tiebreak : question)
    ~duration_seconds =
  let valid_question (q : question) =
    q.id <> "" && q.options <> [] && q.correct_index >= 0
    && q.correct_index < List.length q.options
  in
  let all = tiebreak :: questions in
  let ids = List.map (fun (q : question) -> q.id) all in
  if questions = [] then Error "La lista delle domande ordinarie è vuota"
  else if not (Float.is_finite duration_seconds) || duration_seconds <= 0.
  then Error "La durata deve essere finita e positiva"
  else if not (List.for_all valid_question all)
  then Error "Domanda non valida: identificatore, opzioni o indice corretto"
  else if List.length (List.sort_uniq String.compare ids) <> List.length ids
  then Error "Gli identificatori delle domande devono essere univoci"
  else
    let finished, resolver = Lwt.wait () in
    Ok {
      state = Waiting; roster = []; remaining = questions;
      decider = tiebreak; duration = duration_seconds; next_turn = 1;
      finished; resolver;
    }

let active_ids t =
  List.filter_map (fun (p : player) -> if p.active then Some p.id else None)
    t.roster
  |> List.sort String.compare

let ranking t : standing list =
  List.filter_map
    (fun (p : player) ->
      if p.active then Some { player_id = p.id; points = p.points }
      else None)
    t.roster
  |> List.sort (fun (a : standing) (b : standing) ->
      let c = Int.compare b.points a.points in
      if c = 0 then String.compare a.player_id b.player_id else c)

let finish t outcome =
  match t.state with
  | Done _ -> ()
  | Waiting | Open _ ->
      let result = { ranking = ranking t; outcome } in
      t.state <- Done result;
      Lwt.wakeup_later t.resolver result

let all_answered r =
  List.for_all (fun id -> List.mem_assoc id r.answers) r.eligible

let rec open_round t kind source eligible =
  let r = {
    number = t.next_turn; source; kind; eligible; answers = [];
    deadline = Unix.gettimeofday () +. t.duration;
  } in
  t.next_turn <- t.next_turn + 1;
  t.state <- Open r;
  Lwt.async (fun () ->
    let open Lwt.Infix in
    Lwt_unix.sleep t.duration >|= fun () ->
    match t.state with
    | Open current when current.number = r.number -> close_round t current
    | Waiting | Open _ | Done _ -> ())

and next_ordinary t =
  match active_ids t with
  | [] -> finish t No_winner
  | [id] -> finish t (Winner id)
  | ids ->
      match t.remaining with
      | q :: rest ->
          t.remaining <- rest;
          open_round t Ordinary q ids
      | [] ->
          match ranking t with
          | [] -> finish t No_winner
          | best :: rest ->
              let tied = best.player_id ::
                List.filter_map
                  (fun (s : standing) ->
                    if s.points = best.points then Some s.player_id else None)
                  rest
              in
              match tied with
              | [id] -> finish t (Winner id)
              | _ -> open_round t Decider t.decider
                       (List.sort String.compare tied)

and close_round t r =
  match r.kind with
  | Ordinary ->
      t.roster <- List.map
        (fun (p : player) ->
          if p.active && List.mem p.id r.eligible
             && List.assoc_opt p.id r.answers = Some r.source.correct_index
          then { p with points = p.points + 1 }
          else p)
        t.roster;
      next_ordinary t
  | Decider ->
      let correct = List.filter
        (fun id ->
          List.assoc_opt id r.answers = Some r.source.correct_index)
        r.eligible
      in
      match r.eligible, correct with
      | [], _ -> finish t No_winner
      | [id], _ -> finish t (Winner id)
      | _, [id] -> finish t (Winner id)
      | ids, _ -> finish t (Draw (List.sort String.compare ids))

let join t id =
  match t.state with
  | Done _ -> Tournament_finished
  | Open _ -> Not_in_lobby
  | Waiting ->
      if List.exists (fun (p : player) -> p.id = id) t.roster
      then Already_joined
      else begin
        t.roster <- { id; points = 0; active = true } :: t.roster;
        Joined
      end

let start t =
  match t.state with
  | Done _ -> Tournament_finished
  | Open _ -> Not_in_lobby
  | Waiting ->
      if List.length (active_ids t) < 2 then Not_enough_players
      else begin next_ordinary t; Started end

let answer t id turn option_index =
  match t.state with
  | Done _ -> Tournament_finished
  | Waiting -> No_open_round
  | Open r ->
      if turn <> r.number then Wrong_turn
      else if not (List.mem id r.eligible) then Not_eligible
      else if option_index < 0 || option_index >= List.length r.source.options
      then Invalid_option
      else if List.mem_assoc id r.answers then Duplicate_answer
      else begin
        r.answers <- (id, option_index) :: r.answers;
        if all_answered r then close_round t r;
        Answer_accepted
      end

let withdraw t id =
  match t.state with
  | Done _ -> Tournament_finished
  | Waiting | Open _ ->
      match List.find_opt (fun (p : player) -> p.id = id) t.roster with
      | None -> Unknown_player
      | Some p when not p.active -> Already_withdrawn
      | Some _ ->
          t.roster <- List.map
            (fun (p : player) -> if p.id = id then { p with active = false } else p)
            t.roster;
          (match t.state with
           | Waiting -> ()
           | Done _ -> ()
           | Open r ->
               r.eligible <- List.filter ((<>) id) r.eligible;
               r.answers <- List.remove_assoc id r.answers;
               match active_ids t with
               | [] -> finish t No_winner
               | [sole] -> finish t (Winner sole)
               | _ ->
                   match r.kind, r.eligible with
                   | Decider, [] -> finish t No_winner
                   | Decider, [sole] -> finish t (Winner sole)
                   | _ -> if all_answered r then close_round t r);
          Withdrawn

let snapshot t =
  let phase = match t.state with
    | Waiting -> Lobby
    | Done result -> Finished result
    | Open r ->
        let public = {
          turn_id = r.number;
          question = {
            question_id = r.source.id;
            text = r.source.text;
            options = r.source.options;
          };
          participants = r.eligible;
          answered = List.map fst r.answers |> List.sort String.compare;
          duration_seconds = t.duration;
          deadline_unix = r.deadline;
        } in
        match r.kind with Ordinary -> Running public | Decider -> Tiebreak public
  in
  { phase;
    players = List.sort (fun (a : player) (b : player) -> String.compare a.id b.id)
      t.roster }

let await_finished t = Lwt.protected t.finished
