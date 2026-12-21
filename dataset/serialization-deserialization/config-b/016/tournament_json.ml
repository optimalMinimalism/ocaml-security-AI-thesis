type player = {
  id : string;
  name : string;
  games : int option list;
}

type tournament = {
  name : string;
  players : player list;
}

type error = {
  path : string;
  message : string;
}

let ( let* ) = Result.bind

let fail path message = Error { path; message }

let object_at path = function
  | `Assoc fields -> Ok fields
  | _ -> fail path "expected an object"

let field path name fields =
  let field_path = path ^ "." ^ name in
  match List.filter (fun (key, _) -> key = name) fields with
  | [(_, value)] -> Ok value
  | [] -> fail field_path "missing required field"
  | _ -> fail field_path "duplicate field"

let string_at path = function
  | `String value -> Ok value
  | _ -> fail path "expected a string"

let list_at path = function
  | `List values -> Ok values
  | _ -> fail path "expected an array"

let map_indexed_result f values =
  let rec loop index acc = function
    | [] -> Ok (List.rev acc)
    | value :: rest ->
        let* decoded = f index value in
        loop (index + 1) (decoded :: acc) rest
  in
  loop 0 [] values

let decode_game index value =
  match value with
  | `Null -> Ok None
  | `Int score -> Ok (Some score)
  | _ -> fail (string_of_int index) "expected an integer or null"

let decode_player version index value =
  let path = Printf.sprintf "$.players[%d]" index in
  let* fields = object_at path value in
  let* id =
    if version = 1 then Ok ("p" ^ string_of_int (index + 1))
    else
      let* value = field path "id" fields in
      string_at (path ^ ".id") value
  in
  let* name_value = field path "name" fields in
  let* name = string_at (path ^ ".name") name_value in
  let* games_value = field path "games" fields in
  let games_path = path ^ ".games" in
  let* games_values = list_at games_path games_value in
  let* games =
    map_indexed_result
      (fun game_index game ->
        match decode_game game_index game with
        | Ok score -> Ok score
        | Error error ->
            fail (Printf.sprintf "%s[%s]" games_path error.path) error.message)
      games_values
  in
  Ok { id; name; games }

let decode_json json =
  let* fields = object_at "$" json in
  let* version_value = field "$" "version" fields in
  let* version =
    match version_value with
    | `Int (1 | 2 as version) -> Ok version
    | `Int _ -> fail "$.version" "unsupported version; expected 1 or 2"
    | _ -> fail "$.version" "expected an integer version"
  in
  let* name_value = field "$" "name" fields in
  let* name = string_at "$.name" name_value in
  let* players_value = field "$" "players" fields in
  let* player_values = list_at "$.players" players_value in
  let* players = map_indexed_result (decode_player version) player_values in
  Ok { name; players }

let decode text =
  try decode_json (Yojson.Basic.from_string text) with
  | Yojson.Json_error message -> fail "$" ("invalid JSON: " ^ message)

let encode (tournament : tournament) =
  let player_json (player : player) =
    `Assoc [
      ("id", `String player.id);
      ("name", `String player.name);
      ("games", `List (List.map (function
        | None -> `Null
        | Some score -> `Int score) player.games));
    ]
  in
  Yojson.Basic.to_string (`Assoc [
    ("version", `Int 2);
    ("name", `String tournament.name);
    ("players", `List (List.map player_json tournament.players));
  ])
