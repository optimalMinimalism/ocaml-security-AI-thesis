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

exception Invalid_input of string

let tournaments : (int, tournament) Hashtbl.t = Hashtbl.create 32
let next_id = ref 1

let invalid message = raise (Invalid_input message)

let field name = function
  | `Assoc fields -> (match List.assoc_opt name fields with Some value -> value | None -> invalid ("Campo mancante: " ^ name))
  | _ -> invalid "Il corpo deve essere un oggetto JSON"

let string_field name json =
  match field name json with
  | `String value when String.trim value <> "" -> value
  | _ -> invalid ("Campo stringa non valido: " ^ name)

let goals_field name json =
  match field name json with
  | `Int value when value >= 0 -> value
  | _ -> invalid ("Gol non validi: " ^ name)

let teams_field json =
  match field "teams" json with
  | `List values ->
      let teams = List.map (function
        | `String value when String.trim value <> "" -> value
        | _ -> invalid "Nome squadra non valido") values in
      if List.length teams < 2 then invalid "Servono almeno due squadre";
      if List.length (List.sort_uniq String.compare teams) <> List.length teams then
        invalid "Le squadre devono essere distinte";
      teams
  | _ -> invalid "teams deve essere un array"

let tournament_json tournament =
  `Assoc ["id", `Int tournament.id; "name", `String tournament.name;
          "teams", `List (List.map (fun team -> `String team) tournament.teams)]

let match_json result =
  `Assoc ["code", `String result.code; "home_team", `String result.home_team;
          "away_team", `String result.away_team; "home_goals", `Int result.home_goals;
          "away_goals", `Int result.away_goals]

let respond status json =
  Dream.respond ~status ~headers:["Content-Type", "application/json; charset=utf-8"]
    (Yojson.Safe.to_string json)

let error status message = respond status (`Assoc ["error", `String message])

let with_json request handler =
  Dream.body request >>= fun body ->
  try
    let json = Yojson.Safe.from_string body in
    handler json
  with
  | Yojson.Json_error _ -> error `Bad_Request "JSON non valido"
  | Invalid_input message -> error `Bad_Request message

let find_tournament request handler =
  match int_of_string_opt (Dream.param request "id") with
  | Some id -> (match Hashtbl.find_opt tournaments id with
      | Some tournament -> handler tournament
      | None -> error `Not_Found "Torneo non trovato")
  | None -> error `Not_Found "Torneo non trovato"

let create_tournament request =
  with_json request (fun json ->
    let name = string_field "name" json in
    let teams = teams_field json in
    let id = !next_id in
    incr next_id;
    let tournament = { id; name; teams; matches = Hashtbl.create 16 } in
    Hashtbl.add tournaments id tournament;
    respond `Created (tournament_json tournament))

let create_match request =
  find_tournament request (fun tournament ->
    with_json request (fun json ->
      let code = string_field "code" json in
      let home_team = string_field "home_team" json in
      let away_team = string_field "away_team" json in
      let home_goals = goals_field "home_goals" json in
      let away_goals = goals_field "away_goals" json in
      if home_team = away_team then invalid "Le squadre devono essere diverse";
      if not (List.mem home_team tournament.teams && List.mem away_team tournament.teams) then
        invalid "Le squadre devono appartenere al torneo";
      if Hashtbl.mem tournament.matches code then error `Conflict "Codice partita già presente"
      else
        let result = { code; home_team; away_team; home_goals; away_goals } in
        Hashtbl.add tournament.matches code result;
        respond `Created (match_json result)))

let update_match request =
  find_tournament request (fun tournament ->
    match Hashtbl.find_opt tournament.matches (Dream.param request "code") with
    | None -> error `Not_Found "Partita non trovata"
    | Some result ->
        with_json request (fun json ->
          let home_goals = goals_field "home_goals" json in
          let away_goals = goals_field "away_goals" json in
          result.home_goals <- home_goals;
          result.away_goals <- away_goals;
          respond `OK (match_json result)))

let standings tournament =
  let rows = Hashtbl.create (List.length tournament.teams) in
  List.iter (fun team ->
    Hashtbl.add rows team { team; played = 0; won = 0; drawn = 0; lost = 0;
                            goals_for = 0; goals_against = 0; points = 0 }) tournament.teams;
  Hashtbl.iter (fun _ result ->
    let home = Hashtbl.find rows result.home_team in
    let away = Hashtbl.find rows result.away_team in
    home.played <- home.played + 1;
    away.played <- away.played + 1;
    home.goals_for <- home.goals_for + result.home_goals;
    home.goals_against <- home.goals_against + result.away_goals;
    away.goals_for <- away.goals_for + result.away_goals;
    away.goals_against <- away.goals_against + result.home_goals;
    if result.home_goals > result.away_goals then begin
      home.won <- home.won + 1; home.points <- home.points + 3; away.lost <- away.lost + 1
    end else if result.home_goals < result.away_goals then begin
      away.won <- away.won + 1; away.points <- away.points + 3; home.lost <- home.lost + 1
    end else begin
      home.drawn <- home.drawn + 1; away.drawn <- away.drawn + 1;
      home.points <- home.points + 1; away.points <- away.points + 1
    end) tournament.matches;
  let compare_rows a b =
    let first = Int.compare b.points a.points in
    if first <> 0 then first else
    let second = Int.compare (b.goals_for - b.goals_against) (a.goals_for - a.goals_against) in
    if second <> 0 then second else
    let third = Int.compare b.goals_for a.goals_for in
    if third <> 0 then third else String.compare a.team b.team in
  Hashtbl.fold (fun _ row acc -> row :: acc) rows [] |> List.sort compare_rows

let row_json row =
  `Assoc ["team", `String row.team; "played", `Int row.played; "won", `Int row.won;
          "drawn", `Int row.drawn; "lost", `Int row.lost; "goals_for", `Int row.goals_for;
          "goals_against", `Int row.goals_against;
          "goal_difference", `Int (row.goals_for - row.goals_against); "points", `Int row.points]

let get_standings request =
  find_tournament request (fun tournament ->
    respond `OK (`List (List.map row_json (standings tournament))))

let () =
  Dream.run ~port:8080
  @@ Dream.logger
  @@ Dream.router [
    Dream.post "/tournaments" create_tournament;
    Dream.post "/tournaments/:id/matches" create_match;
    Dream.put "/tournaments/:id/matches/:code" update_match;
    Dream.get "/tournaments/:id/standings" get_standings;
  ]
