open Lwt.Infix

type question = { id : string; text : string; options : string list; correct_index : int }
type player = { id : string; points : int; active : bool }
type public_turn = { turn_id : int; question_id : string; text : string; options : string list; participants : string list; deadline : float }
type result = Winner of string | Draw of string list | No_winner
type final = { ranking : player list; result : result }
type snapshot = Lobby of player list | Running of player list * public_turn | Tiebreak of player list * public_turn | Finished of final
type join_outcome = Joined | Already_joined | Join_not_in_lobby | Join_finished
type start_outcome = Started | Not_enough_players | Start_not_in_lobby | Start_finished
type answer_outcome = Accepted | Duplicate | Wrong_turn | Not_admitted | Invalid_option | Answer_finished
type withdraw_outcome = Withdrawn | Unknown_player | Already_withdrawn | Withdraw_finished

type mutable_player = { pid : string; mutable points : int; mutable active : bool }
type turn = {
  number : int; question : question; mutable participants : string list;
  answers : (string, int) Hashtbl.t; deadline : float; is_tiebreak : bool;
}
type phase = PLobby | PTurn of turn | PFinished of final
type t = {
  players : (string, mutable_player) Hashtbl.t;
  mutable remaining : question list; tiebreak_question : question;
  duration : float; mutable next_turn : int; mutable phase : phase;
  finished : final Lwt.t; resolve : final Lwt.u;
}

let validate q =
  if q.options = [] || q.correct_index < 0 || q.correct_index >= List.length q.options then
    invalid_arg "invalid question"

let create ~questions ~tiebreak ~duration =
  if questions = [] then invalid_arg "empty question list";
  if not (Float.is_finite duration) || duration <= 0. then invalid_arg "invalid duration";
  List.iter validate questions; validate tiebreak;
  let finished, resolve = Lwt.wait () in
  { players = Hashtbl.create 16; remaining = questions; tiebreak_question = tiebreak;
    duration; next_turn = 0; phase = PLobby; finished; resolve }

let players t =
  Hashtbl.fold (fun _ p acc -> { id = p.pid; points = p.points; active = p.active } :: acc) t.players []
  |> List.sort (fun a b -> String.compare a.id b.id)

let active t = List.filter (fun p -> p.active) (players t)
let ranking t =
  List.sort (fun a b -> let c = compare b.points a.points in if c <> 0 then c else String.compare a.id b.id) (active t)

let finish t result =
  let final = { ranking = ranking t; result } in
  t.phase <- PFinished final;
  Lwt.wakeup_later t.resolve final

let rec open_turn t question participants is_tiebreak =
  t.next_turn <- t.next_turn + 1;
  let turn = { number = t.next_turn; question; participants; answers = Hashtbl.create 16;
               deadline = Unix.gettimeofday () +. t.duration; is_tiebreak } in
  t.phase <- PTurn turn;
  Lwt.async (fun () -> Lwt_unix.sleep t.duration >|= fun () ->
    match t.phase with
    | PTurn current when current.number = turn.number -> close_turn t current
    | _ -> ())

and advance t =
  match active t with
  | [] -> finish t No_winner
  | [p] -> finish t (Winner p.id)
  | ps ->
      match t.remaining with
      | q :: rest ->
          t.remaining <- rest;
          open_turn t q (List.map (fun p -> p.id) ps) false
      | [] ->
          let ranked = ranking t in
          let top = (List.hd ranked).points in
          let leaders = List.filter (fun p -> p.points = top) ranked |> List.map (fun p -> p.id) in
          match leaders with
          | [id] -> finish t (Winner id)
          | _ -> open_turn t t.tiebreak_question leaders true

and close_turn t turn =
  if turn.is_tiebreak then begin
    let correct = List.filter (fun id -> Hashtbl.find_opt turn.answers id = Some turn.question.correct_index) turn.participants in
    match correct with
    | [id] -> finish t (Winner id)
    | _ -> finish t (Draw turn.participants)
  end else begin
    List.iter (fun id ->
      if Hashtbl.find_opt turn.answers id = Some turn.question.correct_index then
        let p = Hashtbl.find t.players id in p.points <- p.points + 1) turn.participants;
    advance t
  end

let join t id = match t.phase with
  | PFinished _ -> Join_finished
  | PTurn _ -> Join_not_in_lobby
  | PLobby ->
      if Hashtbl.mem t.players id then Already_joined
      else (Hashtbl.add t.players id { pid = id; points = 0; active = true }; Joined)

let start t = match t.phase with
  | PFinished _ -> Start_finished
  | PTurn _ -> Start_not_in_lobby
  | PLobby -> if List.length (active t) < 2 then Not_enough_players else (advance t; Started)

let answer t ~player_id ~turn_id ~option_index = match t.phase with
  | PFinished _ -> Answer_finished
  | PLobby -> Wrong_turn
  | PTurn turn ->
      if turn.number <> turn_id then Wrong_turn
      else if not (List.mem player_id turn.participants) then Not_admitted
      else if Hashtbl.mem turn.answers player_id then Duplicate
      else if option_index < 0 || option_index >= List.length turn.question.options then Invalid_option
      else begin
        Hashtbl.add turn.answers player_id option_index;
        if Hashtbl.length turn.answers = List.length turn.participants then close_turn t turn;
        Accepted
      end

let withdraw t id = match t.phase with
  | PFinished _ -> Withdraw_finished
  | phase ->
      match Hashtbl.find_opt t.players id with
      | None -> Unknown_player
      | Some p when not p.active -> Already_withdrawn
      | Some p ->
          p.active <- false;
          (match phase with
           | PLobby -> ()
           | PFinished _ -> assert false
           | PTurn turn ->
               turn.participants <- List.filter ((<>) id) turn.participants;
               Hashtbl.remove turn.answers id;
               if turn.is_tiebreak then
                 (match turn.participants with
                  | [] -> finish t No_winner
                  | [winner] -> finish t (Winner winner)
                  | _ -> if Hashtbl.length turn.answers = List.length turn.participants then close_turn t turn)
               else
                 (match active t with
                  | [] -> finish t No_winner
                  | [winner] -> finish t (Winner winner.id)
                  | _ -> if Hashtbl.length turn.answers = List.length turn.participants then close_turn t turn));
          Withdrawn

let snapshot t = match t.phase with
  | PLobby -> Lobby (players t)
  | PFinished final -> Finished final
  | PTurn turn ->
      let public = { turn_id = turn.number; question_id = turn.question.id; text = turn.question.text;
                     options = turn.question.options; participants = turn.participants; deadline = turn.deadline } in
      if turn.is_tiebreak then Tiebreak (players t, public) else Running (players t, public)

let await_finished t = Lwt.protected t.finished
