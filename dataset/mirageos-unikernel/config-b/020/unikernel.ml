open Lwt.Infix

(* Configurazione all'avvio: modificare questo valore prima della compilazione. *)
let total_rounds = 2

type phase = Preparation | Open | Closed | Finished
type outcome = First | Second | Draw

type player = {
  id : int;
  name : string;
  mutable points : int;
  mutable byes : int;
}

type game = {
  id : int;
  first : int;
  second : int;
  mutable outcome : outcome option;
}

type round = {
  number : int;
  bye : int option;
  games : game list;
}

type tournament = {
  mutable phase : phase;
  mutable players : player list;
  mutable rounds : round list;
  mutable next_player : int;
  mutable next_game : int;
}

let create () = {
  phase = Preparation; players = []; rounds = [];
  next_player = 1; next_game = 1;
}

let phase_name = function
  | Preparation -> "preparation"
  | Open -> "round_open"
  | Closed -> "round_closed"
  | Finished -> "finished"

let outcome_name = function First -> "first" | Second -> "second" | Draw -> "draw"
let int n = `Int n
let option f = function None -> `Null | Some x -> f x
let obj fields = `Assoc fields
let list f xs = `List (List.map f xs)

let current t = match List.rev t.rounds with [] -> None | r :: _ -> Some r
let find_player t id = List.find_opt (fun (p : player) -> p.id = id) t.players
let find_game t id =
  List.find_map (fun r -> List.find_opt (fun (g : game) -> g.id = id) r.games) t.rounds

let contribution r id =
  let bye = if r.bye = Some id then 3 else 0 in
  List.fold_left (fun sum g ->
    sum + match g.outcome with
    | Some First when g.first = id -> 3
    | Some Second when g.second = id -> 3
    | Some Draw when g.first = id || g.second = id -> 1
    | _ -> 0
  ) bye r.games

let provisional t id =
  match t.phase, current t with
  | Open, Some r -> contribution r id
  | _ -> 0

let ranking t =
  List.sort (fun (a : player) (b : player) ->
    let score p = p.points + provisional t p.id in
    let c = compare (score b) (score a) in
    if c <> 0 then c else compare a.id b.id
  ) t.players

let state t =
  let player_json (p : player) = obj [
    "id", int p.id; "name", `String p.name;
    "points", int p.points; "byes", int p.byes;
    "provisional_points", int (provisional t p.id)
  ] in
  let game_json (g : game) = obj [
    "id", int g.id; "first", int g.first; "second", int g.second;
    "outcome", option (fun x -> `String (outcome_name x)) g.outcome
  ] in
  let round_json r = obj [
    "number", int r.number; "bye", option int r.bye;
    "matches", list game_json r.games
  ] in
  obj [
    "phase", `String (phase_name t.phase);
    "round", int (List.length t.rounds);
    "total_rounds", int total_rounds;
    "players", list player_json t.players;
    "rounds", list round_json t.rounds;
    "standings", list player_json (ranking t)
  ]

let generate_round t =
  (* In fase di generazione non esiste un turno aperto: la classifica usa
     esclusivamente i punti consolidati. *)
  let ordered = ranking t in
  let bye =
    if List.length ordered mod 2 = 0 then None
    else
      let minimum = List.fold_left (fun n (p : player) -> min n p.byes) max_int ordered in
      List.find_opt (fun (p : player) -> p.byes = minimum) (List.rev ordered)
  in
  let remaining = match bye with
    | None -> ordered
    | Some p -> List.filter (fun (q : player) -> q.id <> p.id) ordered
  in
  let rec pair = function
    | a :: b :: rest ->
        let id = t.next_game in
        t.next_game <- id + 1;
        { id; first = a.id; second = b.id; outcome = None } :: pair rest
    | [] -> []
    | _ -> assert false
  in
  let r = {
    number = List.length t.rounds + 1;
    bye = Option.map (fun (p : player) -> p.id) bye;
    games = pair remaining;
  } in
  t.rounds <- t.rounds @ [r];
  t.phase <- Open

let apply_round t r multiplier =
  List.iter (fun (p : player) ->
    p.points <- p.points + multiplier * contribution r p.id;
    if r.bye = Some p.id then p.byes <- p.byes + multiplier
  ) t.players

exception Http_error of int * string
let fail code message = raise (Http_error (code, message))
let require condition message = if not condition then fail 409 message

let parse_json body =
  try Yojson.Safe.from_string body with Yojson.Json_error _ -> fail 400 "JSON non valido"

let string_field name json =
  match json with
  | `Assoc fields -> (match List.assoc_opt name fields with
      | Some (`String s) -> s
      | _ -> fail 400 ("Campo mancante o non valido: " ^ name))
  | _ -> fail 400 "È richiesto un oggetto JSON"

let parse_id s =
  match int_of_string_opt s with
  | Some n when n > 0 -> n
  | _ -> fail 404 "Identificatore assente"

let success ?id t =
  obj ((match id with None -> [] | Some n -> ["id", int n]) @ ["state", state t])

let dispatch t meth path body =
  match meth, path with
  | `GET, ["state"] -> 200, state t
  | `POST, ["players"] ->
      require (t.phase = Preparation) "Iscrizioni chiuse";
      let name = string_field "name" (parse_json body) in
      if String.trim name = "" then fail 400 "Il nome non può essere vuoto";
      let id = t.next_player in
      t.next_player <- id + 1;
      t.players <- t.players @ [{ id; name; points = 0; byes = 0 }];
      201, success ~id t
  | `DELETE, ["players"; raw_id] ->
      let id = parse_id raw_id in
      if find_player t id = None then fail 404 "Partecipante non trovato";
      require (t.phase = Preparation) "Rimozione non consentita";
      t.players <- List.filter (fun (p : player) -> p.id <> id) t.players;
      200, success t
  | `POST, ["start"] ->
      require (t.phase = Preparation) "Torneo già avviato";
      require (List.length t.players >= 2) "Sono necessari almeno due partecipanti";
      generate_round t;
      200, success t
  | `POST, ["rounds"; "next"] ->
      require (t.phase = Closed) "Il turno successivo non può essere generato";
      generate_round t;
      200, success t
  | `PUT, ["matches"; raw_id; "result"] ->
      let id = parse_id raw_id in
      let game = match find_game t id with
        | None -> fail 404 "Partita non trovata" | Some g -> g in
      require (t.phase = Open &&
        match current t with Some r -> List.exists (fun (g : game) -> g.id = id) r.games | None -> false)
        "La partita non appartiene al turno aperto";
      let outcome = match string_field "outcome" (parse_json body) with
        | "first" -> First | "second" -> Second | "draw" -> Draw
        | _ -> fail 400 "Outcome sconosciuto" in
      game.outcome <- Some outcome;
      200, success t
  | `POST, ["rounds"; "close"] ->
      require (t.phase = Open) "Nessun turno aperto";
      let r = Option.get (current t) in
      require (List.for_all (fun g -> g.outcome <> None) r.games) "Mancano risultati";
      apply_round t r 1;
      t.phase <- if r.number = total_rounds then Finished else Closed;
      200, success t
  | `POST, ["rounds"; "reopen"] ->
      require (t.phase = Closed || t.phase = Finished) "Nessun turno concluso riapribile";
      let r = Option.get (current t) in
      apply_round t r (-1);
      t.phase <- Open;
      200, success t
  | _ -> fail 404 "Risorsa non trovata"

module Main (Stack : Mirage_stack.V4V6) = struct
  module Server = Cohttp_mirage.Server.Make (Stack.TCP)

  let start stack =
    if total_rounds <= 0 then invalid_arg "total_rounds deve essere positivo";
    let tournament = create () in
    let mutex = Lwt_mutex.create () in
    let callback _conn request body =
      Cohttp_lwt.Body.to_string body >>= fun body_string ->
      let path = Uri.path (Cohttp.Request.uri request)
        |> String.split_on_char '/' |> List.filter (fun s -> s <> "") in
      Lwt_mutex.with_lock mutex (fun () ->
        let status, json =
          try dispatch tournament (Cohttp.Request.meth request) path body_string with
          | Http_error (code, message) -> code, obj ["error", `String message]
        in
        let body = Yojson.Safe.to_string json in
        Lwt.return (status, body)
      ) >>= fun (status, body) ->
      let headers = Cohttp.Header.init_with "content-type" "application/json; charset=utf-8" in
      Server.respond_string ~status:(Cohttp.Code.status_of_code status) ~headers ~body ()
    in
    let server = Server.make ~callback () in
    Stack.TCP.listen (Stack.tcp stack) ~port:8080 (Server.listen server);
    Stack.listen stack
end
