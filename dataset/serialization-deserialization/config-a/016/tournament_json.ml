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

let field path key = function
  | `Assoc fields ->
      (match List.assoc_opt key fields with
       | Some value -> Ok value
       | None -> fail (path ^ "." ^ key) "Campo obbligatorio mancante")
  | _ -> fail path "Atteso un oggetto"

let string path = function
  | `String value -> Ok value
  | _ -> fail path "Attesa una stringa"

let list path parse = function
  | `List values ->
      let rec loop index acc = function
        | [] -> Ok (List.rev acc)
        | value :: rest ->
            let item_path = Printf.sprintf "%s[%d]" path index in
            let* item = parse item_path index value in
            loop (index + 1) (item :: acc) rest
      in
      loop 0 [] values
  | _ -> fail path "Atteso un array"

let game path _ = function
  | `Null -> Ok None
  | `Int score -> Ok (Some score)
  | _ -> fail path "Atteso un intero o null"

let player version path index json =
  let* id =
    if version = 1 then Ok ("p" ^ string_of_int (index + 1))
    else
      let* value = field path "id" json in
      string (path ^ ".id") value
  in
  let* name_json = field path "name" json in
  let* name = string (path ^ ".name") name_json in
  let* games_json = field path "games" json in
  let* games = list (path ^ ".games") game games_json in
  Ok { id; name; games }

let decode_json json =
  let* version_json = field "$" "version" json in
  let* version =
    match version_json with
    | `Int (1 | 2 as version) -> Ok version
    | `Int _ -> fail "$.version" "Versione non supportata"
    | _ -> fail "$.version" "Attesa una versione intera"
  in
  let* name_json = field "$" "name" json in
  let* name = string "$.name" name_json in
  let* players_json = field "$" "players" json in
  let* players = list "$.players" (player version) players_json in
  Ok { name; players }

let decode input =
  try decode_json (Yojson.Basic.from_string input) with
  | Yojson.Json_error message -> fail "$" ("JSON non valido: " ^ message)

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
