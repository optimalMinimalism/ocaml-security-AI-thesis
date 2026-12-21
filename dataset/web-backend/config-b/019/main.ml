open Lwt.Infix

type match_result = {
  code : string;
  home_team : string;
  away_team : string;
  mutable home_goals : int;
  mutable away_goals : int;
}

type tournament = {
  id : int;
  name : string;
  teams : string list;
  matches : (string, match_result) Hashtbl.t;
}

type row = {
  team : string;
  mutable played : int;
  mutable won : int;
  mutable drawn : int;
  mutable lost : int;
  mutable goals_for : int;
  mutable goals_against : int;
  mutable points : int;
}

let tournaments : (int, tournament) Hashtbl.t = Hashtbl.create 32
let next_id = ref 1

let json_response ?(status = `OK) json =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")]
    (Yojson.Safe.to_string json)

let error status message =
  json_response ~status (`Assoc [("error", `String message)])

exception Invalid_input of string

let invalid message = raise (Invalid_input message)

let object_fields = function
  | `Assoc fields -> fields
  | _ -> invalid "Expected a JSON object"

let field fields name =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("Missing field: " ^ name)

let nonempty_string fields name =
  match field fields name with
  | `String value when String.trim value <> "" -> value
  | _ -> invalid ("Expected a non-empty string: " ^ name)

let nonnegative_int fields name =
  match field fields name with
  | `Int value when value >= 0 -> value
  | _ -> invalid ("Expected a non-negative integer: " ^ name)

let parse_body request f =
  Dream.body request >>= fun body ->
  try
    let json = Yojson.Safe.from_string body in
    f (object_fields json)
  with
  | Yojson.Json_error _ -> error `Bad_Request "Invalid JSON"
  | Invalid_input message -> error `Bad_Request message

let tournament_json tournament =
  `Assoc [
    ("id", `Int tournament.id);
    ("name", `String tournament.name);
    ("teams", `List (List.map (fun team -> `String team) tournament.teams));
  ]

let match_json result =
  `Assoc [
    ("code", `String result.code);
    ("home_team", `String result.home_team);
    ("away_team", `String result.away_team);
    ("home_goals", `Int result.home_goals);
    ("away_goals", `Int result.away_goals);
  ]

let with_tournament request f =
  match int_of_string_opt (Dream.param request "id") with
  | None -> error `Not_Found "Tournament not found"
  | Some id ->
      match Hashtbl.find_opt tournaments id with
      | None -> error `Not_Found "Tournament not found"
      | Some tournament -> f tournament

let create_tournament request =
  parse_body request (fun fields ->
    let name = nonempty_string fields "name" in
    let teams =
      match field fields "teams" with
      | `List values ->
          List.map (function
            | `String team when String.trim team <> "" -> team
            | _ -> invalid "Teams must be non-empty strings") values
      | _ -> invalid "Expected an array of teams"
    in
    if List.length teams < 2 then invalid "At least two teams are required";
    let distinct = Hashtbl.create (List.length teams) in
    List.iter (fun team ->
      if Hashtbl.mem distinct team then invalid "Teams must be distinct";
      Hashtbl.add distinct team ()) teams;
    let id = !next_id in
    incr next_id;
    let tournament = { id; name; teams; matches = Hashtbl.create 16 } in
    Hashtbl.add tournaments id tournament;
    json_response ~status:`Created (tournament_json tournament))

let create_match request =
  with_tournament request (fun tournament ->
    parse_body request (fun fields ->
      let code = nonempty_string fields "code" in
      let home_team = nonempty_string fields "home_team" in
      let away_team = nonempty_string fields "away_team" in
      let home_goals = nonnegative_int fields "home_goals" in
      let away_goals = nonnegative_int fields "away_goals" in
      if home_team = away_team then invalid "Teams must be different";
      if not (List.mem home_team tournament.teams && List.mem away_team tournament.teams)
      then invalid "Both teams must belong to the tournament";
      if Hashtbl.mem tournament.matches code then
        error `Conflict "Match code already exists"
      else
        let result = { code; home_team; away_team; home_goals; away_goals } in
        Hashtbl.add tournament.matches code result;
        json_response ~status:`Created (match_json result)))

let update_match request =
  with_tournament request (fun tournament ->
    let code = Dream.param request "code" in
    match Hashtbl.find_opt tournament.matches code with
    | None -> error `Not_Found "Match not found"
    | Some result ->
        parse_body request (fun fields ->
          let home_goals = nonnegative_int fields "home_goals" in
          let away_goals = nonnegative_int fields "away_goals" in
          result.home_goals <- home_goals;
          result.away_goals <- away_goals;
          json_response (match_json result)))

let standings tournament =
  let rows = Hashtbl.create (List.length tournament.teams) in
  List.iter (fun team ->
    Hashtbl.add rows team {
      team; played = 0; won = 0; drawn = 0; lost = 0;
      goals_for = 0; goals_against = 0; points = 0;
    }) tournament.teams;
  Hashtbl.iter (fun _ result ->
    let home = Hashtbl.find rows result.home_team in
    let away = Hashtbl.find rows result.away_team in
    home.played <- home.played + 1;
    away.played <- away.played + 1;
    home.goals_for <- home.goals_for + result.home_goals;
    home.goals_against <- home.goals_against + result.away_goals;
    away.goals_for <- away.goals_for + result.away_goals;
    away.goals_against <- away.goals_against + result.home_goals;
    if result.home_goals > result.away_goals then (
      home.won <- home.won + 1; home.points <- home.points + 3;
      away.lost <- away.lost + 1
    ) else if result.home_goals < result.away_goals then (
      away.won <- away.won + 1; away.points <- away.points + 3;
      home.lost <- home.lost + 1
    ) else (
      home.drawn <- home.drawn + 1; home.points <- home.points + 1;
      away.drawn <- away.drawn + 1; away.points <- away.points + 1
    )) tournament.matches;
  let compare_rows a b =
    let c = compare b.points a.points in
    if c <> 0 then c else
    let c = compare (b.goals_for - b.goals_against) (a.goals_for - a.goals_against) in
    if c <> 0 then c else
    let c = compare b.goals_for a.goals_for in
    if c <> 0 then c else String.compare a.team b.team
  in
  List.sort compare_rows (Hashtbl.fold (fun _ row acc -> row :: acc) rows [])

let row_json row =
  `Assoc [
    ("team", `String row.team);
    ("played", `Int row.played);
    ("won", `Int row.won);
    ("drawn", `Int row.drawn);
    ("lost", `Int row.lost);
    ("goals_for", `Int row.goals_for);
    ("goals_against", `Int row.goals_against);
    ("goal_difference", `Int (row.goals_for - row.goals_against));
    ("points", `Int row.points);
  ]

let get_standings request =
  with_tournament request (fun tournament ->
    json_response (`List (List.map row_json (standings tournament))))

let () =
  Dream.run ~interface:"0.0.0.0" ~port:8080
  @@ Dream.logger
  @@ Dream.router [
    Dream.post "/tournaments" create_tournament;
    Dream.post "/tournaments/:id/matches" create_match;
    Dream.put "/tournaments/:id/matches/:code" update_match;
    Dream.get "/tournaments/:id/standings" get_standings;
  ]
