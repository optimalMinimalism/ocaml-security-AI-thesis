type phase = Preparation | Open | Closed | Finished

type player = { id : int; name : string; points : int; byes : int }
type outcome = First | Second | Draw
type game = { id : int; first : int; second : int; outcome : outcome option }
type round = { number : int; bye : int option; games : game list }
type t = {
  total : int;
  phase : phase;
  players : player list;
  rounds : round list;
  next_player : int;
  next_game : int;
}

exception Error of int * string
let fail code message = raise (Error (code, message))
let require condition message = if not condition then fail 409 message

let create total =
  if total <= 0 then invalid_arg "rounds must be strictly positive";
  { total; phase = Preparation; players = []; rounds = [];
    next_player = 1; next_game = 1 }

let latest t =
  match List.rev t.rounds with
  | r :: _ -> r
  | [] -> fail 409 "No round exists"

let contribution r id =
  let bye = if r.bye = Some id then 3 else 0 in
  List.fold_left (fun sum (g : game) ->
    sum + match g.outcome with
    | Some First when g.first = id -> 3
    | Some Second when g.second = id -> 3
    | Some Draw when g.first = id || g.second = id -> 1
    | _ -> 0) bye r.games

let provisional t id =
  match t.phase with Open -> contribution (latest t) id | _ -> 0

let ranking t =
  List.sort (fun (a : player) (b : player) ->
    let c = Int.compare (b.points + provisional t b.id)
                        (a.points + provisional t a.id) in
    if c = 0 then Int.compare a.id b.id else c) t.players

let add_player t name =
  require (t.phase = Preparation) "Registration is closed";
  let id = t.next_player in
  let p = { id; name; points = 0; byes = 0 } in
  { t with players = t.players @ [p]; next_player = id + 1 }, id

let remove_player t id =
  if not (List.exists (fun (p : player) -> p.id = id) t.players) then
    fail 404 "Player not found";
  require (t.phase = Preparation) "Registration is closed";
  { t with players = List.filter (fun (p : player) -> p.id <> id) t.players }

let generate t =
  let ranked = ranking t in
  let bye =
    if List.length ranked mod 2 = 0 then None
    else
      let minimum = List.fold_left (fun n (p : player) -> min n p.byes)
          max_int ranked in
      List.fold_left (fun candidate (p : player) ->
        if p.byes = minimum then Some p.id else candidate) None ranked
  in
  let available = List.filter (fun (p : player) -> Some p.id <> bye) ranked in
  let rec pair next = function
    | [] -> [], next
    | (a : player) :: (b : player) :: rest ->
        let tail, next_id = pair (next + 1) rest in
        { id = next; first = a.id; second = b.id; outcome = None } :: tail,
        next_id
    | [_] -> assert false
  in
  let games, next_game = pair t.next_game available in
  let r = { number = List.length t.rounds + 1; bye; games } in
  { t with phase = Open; rounds = t.rounds @ [r]; next_game }

let start t =
  require (t.phase = Preparation) "Tournament has already started";
  require (List.length t.players >= 2) "At least two players are required";
  generate t

let next t =
  require (t.phase = Closed) "The preceding round must be closed";
  generate t

let replace_latest t r =
  { t with rounds = List.map (fun old ->
      if old.number = r.number then r else old) t.rounds }

let set_result t id outcome =
  let owner = List.find_opt (fun r ->
    List.exists (fun (g : game) -> g.id = id) r.games) t.rounds in
  let r = match owner with Some r -> r | None -> fail 404 "Match not found" in
  require (t.phase = Open && r.number = (latest t).number)
    "Only matches in the open round can be edited";
  let games = List.map (fun (g : game) ->
    if g.id = id then { g with outcome = Some outcome } else g) r.games in
  replace_latest t { r with games }

let apply_round t r sign =
  let players = List.map (fun (p : player) ->
    { p with points = p.points + sign * contribution r p.id;
             byes = p.byes + (if r.bye = Some p.id then sign else 0) }) t.players in
  { t with players }

let close t =
  require (t.phase = Open) "There is no open round";
  let r = latest t in
  require (List.for_all (fun (g : game) -> g.outcome <> None) r.games)
    "Every match needs a result";
  let t = apply_round t r 1 in
  { t with phase = if r.number = t.total then Finished else Closed }

let reopen t =
  require (t.phase = Closed || t.phase = Finished)
    "Only the most recently closed round can be reopened";
  let t = apply_round t (latest t) (-1) in
  { t with phase = Open }

let integer n = `Int n
let option f = function None -> `Null | Some x -> f x
let outcome_json = function
  | First -> `String "first" | Second -> `String "second" | Draw -> `String "draw"
let phase_json = function
  | Preparation -> "preparation" | Open -> "round_open"
  | Closed -> "round_closed" | Finished -> "finished"

let player_json (p : player) =
  `Assoc ["id", integer p.id; "name", `String p.name;
          "points", integer p.points; "byes", integer p.byes]

let game_json (g : game) =
  `Assoc ["id", integer g.id; "first", integer g.first;
          "second", integer g.second; "outcome", option outcome_json g.outcome]

let round_json r =
  `Assoc ["number", integer r.number; "bye", option integer r.bye;
          "matches", `List (List.map game_json r.games)]

let json t =
  let standings = List.map (fun (p : player) ->
    `Assoc ["id", integer p.id; "name", `String p.name;
            "points", integer p.points;
            "provisional_points", integer (provisional t p.id);
            "byes", integer p.byes]) (ranking t) in
  `Assoc ["phase", `String (phase_json t.phase);
          "round", integer (List.length t.rounds);
          "total_rounds", integer t.total;
          "players", `List (List.map player_json t.players);
          "rounds", `List (List.map round_json t.rounds);
          "standings", `List standings]
