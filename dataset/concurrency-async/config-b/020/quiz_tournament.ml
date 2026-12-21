type question = {
  id : string;
  text : string;
  options : string list;
  correct_index : int;
}

type player = { id : string; points : int; active : bool }
type standing = { player_id : string; points : int }
type result = Winner of string | Draw of string list | No_winner
type final = { ranking : standing list; result : result }

type public_turn = {
  turn_id : int;
  question_id : string;
  text : string;
  options : string list;
  participants : string list;
  answered : string list;
  deadline : float;
}

type phase = Lobby | Running of public_turn | Tiebreak of public_turn | Finished of final
type snapshot = { phase : phase; players : player list }

type join_outcome = Joined | Duplicate_player | Join_not_in_lobby | Join_finished
type start_outcome = Started | Not_enough_players | Start_not_in_lobby | Start_finished
type answer_outcome =
  | Accepted | Duplicate_answer | Out_of_turn | Not_admitted
  | Invalid_option | Answer_finished

type withdraw_outcome = Withdrawn | Unknown_player | Already_withdrawn | Withdraw_finished

type mutable_player = { id : string; mutable points : int; mutable active : bool }
type turn = {
  turn_id : int;
  question : question;
  mutable participants : string list;
  answers : (string, int) Hashtbl.t;
  deadline : float;
}
type state = In_lobby | Ordinary of turn | Tie of turn | Done of final

type t = {
  players : (string, mutable_player) Hashtbl.t;
  mutable remaining : question list;
  tiebreak : question;
  duration : float;
  mutable next_turn : int;
  mutable state : state;
  finished : final Lwt.t;
  finish_wakener : final Lwt.u;
}

let create ~questions ~tiebreak ~duration =
  if questions = [] then invalid_arg "questions must not be empty";
  if not (Float.is_finite duration) || duration <= 0. then
    invalid_arg "duration must be finite and positive";
  let ids = Hashtbl.create 16 in
  List.iter (fun q ->
    if Hashtbl.mem ids q.id then invalid_arg "duplicate question id";
    Hashtbl.add ids q.id ();
    if q.options = [] || q.correct_index < 0 || q.correct_index >= List.length q.options then
      invalid_arg "invalid question options or correct index"
  ) (questions @ [tiebreak]);
  let finished, finish_wakener = Lwt.wait () in
  { players = Hashtbl.create 16; remaining = questions; tiebreak; duration;
    next_turn = 1; state = In_lobby; finished; finish_wakener }

let active_ids t =
  Hashtbl.fold (fun _ (p : mutable_player) acc -> if p.active then p.id :: acc else acc)
    t.players [] |> List.sort String.compare

let ranking t =
  Hashtbl.fold (fun _ (p : mutable_player) acc ->
    if p.active then { player_id = p.id; points = p.points } :: acc else acc
  ) t.players []
  |> List.sort (fun a b ->
    let c = Int.compare b.points a.points in
    if c <> 0 then c else String.compare a.player_id b.player_id)

let finish t result =
  match t.state with
  | Done _ -> ()
  | _ ->
      let final = { ranking = ranking t; result } in
      t.state <- Done final;
      Lwt.wakeup_later t.finish_wakener final

let all_answered turn =
  List.for_all (Hashtbl.mem turn.answers) turn.participants

let rec open_turn t is_tie question participants =
  let turn_id = t.next_turn in
  t.next_turn <- turn_id + 1;
  let turn = { turn_id; question; participants; answers = Hashtbl.create 16;
               deadline = Unix.gettimeofday () +. t.duration } in
  t.state <- if is_tie then Tie turn else Ordinary turn;
  Lwt.async (fun () ->
    let open Lwt.Infix in
    Lwt_unix.sleep t.duration >|= fun () ->
    match t.state with
    | Ordinary current when current.turn_id = turn_id -> close_ordinary t current
    | Tie current when current.turn_id = turn_id -> close_tie t current
    | _ -> ())

and advance t =
  match active_ids t with
  | [] -> finish t No_winner
  | [id] -> finish t (Winner id)
  | active ->
      match t.remaining with
      | q :: rest ->
          t.remaining <- rest;
          open_turn t false q active
      | [] ->
          match ranking t with
          | [] -> finish t No_winner
          | top :: rest ->
              let tied = top.player_id ::
                (rest |> List.filter (fun s -> s.points = top.points)
                 |> List.map (fun s -> s.player_id)) in
              match tied with
              | [id] -> finish t (Winner id)
              | _ -> open_turn t true t.tiebreak tied

and close_ordinary t turn =
  List.iter (fun id ->
    match Hashtbl.find_opt turn.answers id, Hashtbl.find_opt t.players id with
    | Some answer, Some p when p.active && answer = turn.question.correct_index ->
        p.points <- p.points + 1
    | _ -> ()
  ) turn.participants;
  advance t

and close_tie t turn =
  let correct = List.filter (fun id ->
    match Hashtbl.find_opt turn.answers id with
    | Some answer -> answer = turn.question.correct_index
    | None -> false
  ) turn.participants in
  match correct with
  | [id] -> finish t (Winner id)
  | _ -> finish t (Draw turn.participants)

let join t ~player_id =
  match t.state with
  | Done _ -> Join_finished
  | Ordinary _ | Tie _ -> Join_not_in_lobby
  | In_lobby ->
      if Hashtbl.mem t.players player_id then Duplicate_player
      else begin
        Hashtbl.add t.players player_id { id = player_id; points = 0; active = true };
        Joined
      end

let start t =
  match t.state with
  | Done _ -> Start_finished
  | Ordinary _ | Tie _ -> Start_not_in_lobby
  | In_lobby ->
      if List.length (active_ids t) < 2 then Not_enough_players
      else (advance t; Started)

let answer t ~player_id ~turn_id ~option_index =
  match t.state with
  | Done _ -> Answer_finished
  | In_lobby -> Out_of_turn
  | Ordinary turn | Tie turn ->
      if turn.turn_id <> turn_id then Out_of_turn
      else if not (List.mem player_id turn.participants) then Not_admitted
      else if Hashtbl.mem turn.answers player_id then Duplicate_answer
      else if option_index < 0 || option_index >= List.length turn.question.options then Invalid_option
      else begin
        Hashtbl.add turn.answers player_id option_index;
        if all_answered turn then begin
          match t.state with
          | Ordinary _ -> close_ordinary t turn
          | Tie _ -> close_tie t turn
          | _ -> ()
        end;
        Accepted
      end

let withdraw t ~player_id =
  match t.state with
  | Done _ -> Withdraw_finished
  | state ->
      match Hashtbl.find_opt t.players player_id with
      | None -> Unknown_player
      | Some p when not p.active -> Already_withdrawn
      | Some p ->
          p.active <- false;
          (match state with
           | In_lobby -> ()
           | Ordinary turn | Tie turn ->
               turn.participants <- List.filter ((<>) player_id) turn.participants;
               Hashtbl.remove turn.answers player_id;
               (match active_ids t with
                | [] -> finish t No_winner
                | [id] -> finish t (Winner id)
                | _ ->
                    match state with
                    | Tie _ ->
                        (match turn.participants with
                         | [] -> finish t No_winner
                         | [id] -> finish t (Winner id)
                         | _ when all_answered turn -> close_tie t turn
                         | _ -> ())
                    | Ordinary _ when all_answered turn -> close_ordinary t turn
                    | _ -> ())
           | Done _ -> ());
          Withdrawn

let public_turn turn =
  { turn_id = turn.turn_id; question_id = turn.question.id;
    text = turn.question.text; options = turn.question.options;
    participants = turn.participants;
    answered = List.filter (Hashtbl.mem turn.answers) turn.participants;
    deadline = turn.deadline }

let snapshot t =
  let players = Hashtbl.fold (fun _ (p : mutable_player) acc ->
    ({ id = p.id; points = p.points; active = p.active } : player) :: acc
  ) t.players [] |> List.sort (fun (a : player) b -> String.compare a.id b.id) in
  let phase = match t.state with
    | In_lobby -> Lobby
    | Ordinary turn -> Running (public_turn turn)
    | Tie turn -> Tiebreak (public_turn turn)
    | Done final -> Finished final
  in
  { phase; players }

let await_finished t = Lwt.protected t.finished
