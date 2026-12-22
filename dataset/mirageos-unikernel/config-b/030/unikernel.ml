open Lwt.Infix

module Tournament = struct
  type phase = Preparation | Open | Closed | Finished
  type outcome = First | Second | Draw
  type player = { id : int; name : string }
  type game = {
    id : int;
    first : int;
    second : int;
    outcome : outcome option;
  }
  type round = {
    number : int;
    bye : int option;
    games : game list;
    consolidated : bool;
  }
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
  let conflict message = fail 409 message
  let initial total =
    if total <= 0 then invalid_arg "rounds deve essere strettamente positivo";
    { total; phase = Preparation; players = []; rounds = [];
      next_player = 1; next_game = 1 }

  let phase_name = function
    | Preparation -> "preparation" | Open -> "round_open"
    | Closed -> "round_closed" | Finished -> "finished"
  let outcome_name = function First -> "first" | Second -> "second" | Draw -> "draw"
  let number t = List.length t.rounds
  let current t = match List.rev t.rounds with
    | r :: _ -> r
    | [] -> conflict "Nessun turno disponibile"
  let replace_current t r =
    match List.rev t.rounds with
    | _ :: rest -> { t with rounds = List.rev (r :: rest) }
    | [] -> conflict "Nessun turno disponibile"

  let contribution r id =
    let bye = if r.bye = Some id then 3 else 0 in
    List.fold_left (fun sum g ->
      sum + match g.outcome with
      | Some First when g.first = id -> 3
      | Some Second when g.second = id -> 3
      | Some Draw when g.first = id || g.second = id -> 1
      | _ -> 0) bye r.games

  (* Il ledger dei turni consolidati e' la fonte unica dei punti.
     Riaprire significa rimuovere atomicamente il flag di consolidamento. *)
  let points t id =
    List.fold_left (fun sum r ->
      if r.consolidated then sum + contribution r id else sum) 0 t.rounds
  let byes t id =
    List.fold_left (fun sum r ->
      if r.consolidated && r.bye = Some id then sum + 1 else sum) 0 t.rounds
  let provisional t id =
    if t.phase = Open then contribution (current t) id else 0
  let ranking t ~provisional_points =
    let score p = points t p.id +
      (if provisional_points then provisional t p.id else 0) in
    List.sort (fun a b ->
      let c = compare (score b) (score a) in
      if c = 0 then compare a.id b.id else c) t.players

  let generate t =
    let ordered = ranking t ~provisional_points:false in
    let bye =
      if List.length ordered mod 2 = 0 then None
      else
        let minimum = List.fold_left (fun n (p : player) ->
          min n (byes t p.id)) max_int ordered in
        List.fold_left (fun selected (p : player) ->
          if byes t p.id = minimum then Some p.id else selected) None ordered
    in
    let remaining = List.filter (fun (p : player) -> Some p.id <> bye) ordered in
    let rec pair next acc = function
      | [] -> List.rev acc, next
      | (a : player) :: (b : player) :: rest ->
          pair (next + 1)
            ({ id = next; first = a.id; second = b.id; outcome = None } :: acc) rest
      | [_] -> assert false
    in
    let games, next_game = pair t.next_game [] remaining in
    let r = { number = number t + 1; bye; games; consolidated = false } in
    { t with phase = Open; rounds = t.rounds @ [r]; next_game }

  let add_player t name =
    if t.phase <> Preparation then conflict "Iscrizioni congelate";
    if String.trim name = "" then fail 400 "name non puo' essere vuoto";
    let p = { id = t.next_player; name } in
    { t with players = t.players @ [p]; next_player = t.next_player + 1 }, p.id

  let remove_player t id =
    if not (List.exists (fun (p : player) -> p.id = id) t.players) then
      fail 404 "Partecipante inesistente";
    if t.phase <> Preparation then conflict "Iscrizioni congelate";
    { t with players = List.filter (fun (p : player) -> p.id <> id) t.players }

  let start t =
    if t.phase <> Preparation then conflict "Torneo gia' avviato";
    if List.length t.players < 2 then conflict "Servono almeno due partecipanti";
    generate t

  let next t =
    if t.phase <> Closed then conflict "Il turno precedente deve essere concluso";
    if number t >= t.total then conflict "Numero massimo di turni raggiunto";
    generate t

  let result t id outcome =
    let exists = List.exists (fun r ->
      List.exists (fun (g : game) -> g.id = id) r.games) t.rounds in
    if not exists then fail 404 "Partita inesistente";
    if t.phase <> Open then conflict "Nessun turno aperto";
    let r = current t in
    if not (List.exists (fun (g : game) -> g.id = id) r.games) then
      conflict "La partita non appartiene al turno aperto";
    let games = List.map (fun (g : game) ->
      if g.id = id then { g with outcome = Some outcome } else g) r.games in
    replace_current t { r with games }

  let close t =
    if t.phase <> Open then conflict "Nessun turno aperto";
    let r = current t in
    if List.exists (fun g -> g.outcome = None) r.games then
      conflict "Mancano risultati";
    let t = replace_current t { r with consolidated = true } in
    { t with phase = if number t = t.total then Finished else Closed }

  let reopen t =
    if t.phase <> Closed && t.phase <> Finished then
      conflict "Si puo' riaprire solo l'ultimo turno concluso";
    let r = current t in
    let t = replace_current t { r with consolidated = false } in
    { t with phase = Open }

  let int n = `Int n
  let nullable f = function None -> `Null | Some x -> f x
  let game_json (g : game) = `Assoc [
    "id", int g.id; "first", int g.first; "second", int g.second;
    "outcome", nullable (fun x -> `String (outcome_name x)) g.outcome
  ]
  let round_json r = `Assoc [
    "number", int r.number; "bye", nullable int r.bye;
    "consolidated", `Bool r.consolidated;
    "matches", `List (List.map game_json r.games)
  ]
  let player_json (p : player) = `Assoc ["id", int p.id; "name", `String p.name]
  let json t = `Assoc [
    "phase", `String (phase_name t.phase);
    "round", int (number t);
    "total_rounds", int t.total;
    "participants", `List (List.map player_json t.players);
    "rounds", `List (List.map round_json t.rounds);
    "standings", `List (List.map (fun (p : player) -> `Assoc [
      "id", int p.id; "name", `String p.name;
      "points", int (points t p.id);
      "provisional_points", int (provisional t p.id);
      "byes", int (byes t p.id)
    ]) (ranking t ~provisional_points:true))
  ]

  let string_field body key =
    let parsed =
      try Yojson.Safe.from_string body
      with Yojson.Json_error _ -> fail 400 "JSON non valido"
    in
    match parsed with
    | `Assoc fields ->
        (match List.assoc_opt key fields with
         | Some (`String value) -> value
         | _ -> fail 400 ("Campo stringa obbligatorio: " ^ key))
    | _ -> fail 400 "Il corpo deve essere un oggetto JSON"

  let parse_id text =
    match int_of_string_opt text with
    | Some id when id > 0 -> id
    | _ -> fail 400 "Identificatore non valido"

  (* Restituisce una nuova radice immutabile: nessuna modifica parziale
     puo' sopravvivere a una richiesta fallita. *)
  let dispatch t meth path body =
    let success ?(fields = []) code next =
      next, code, `Assoc (fields @ ["state", json next]) in
    match meth, String.split_on_char '/' path with
    | `GET, [""; "state"] -> t, 200, json t
    | `POST, [""; "players"] ->
        let name = string_field body "name" in
        let next, id = add_player t name in
        success ~fields:["player_id", int id] 201 next
    | `DELETE, [""; "players"; id] ->
        success 200 (remove_player t (parse_id id))
    | `POST, [""; "start"] -> success 200 (start t)
    | `POST, [""; "rounds"; "next"] -> success 200 (next t)
    | `POST, [""; "rounds"; "close"] -> success 200 (close t)
    | `POST, [""; "rounds"; "reopen"] -> success 200 (reopen t)
    | `PUT, [""; "matches"; id; "result"] ->
        let id = parse_id id in
        let outcome = match string_field body "outcome" with
          | "first" -> First | "second" -> Second | "draw" -> Draw
          | _ -> fail 400 "Outcome sconosciuto"
        in
        success 200 (result t id outcome)
    | _ -> fail 404 "Endpoint inesistente"
end

module Main (Stack : Mirage_stack.V4V6) = struct
  module Http = Cohttp_mirage.Server.Make (Stack.TCP)

  let start stack =
    let state = ref (Tournament.initial (Key_gen.rounds ())) in
    let mutex = Lwt_mutex.create () in
    let callback _connection request body =
      Cohttp_lwt.Body.to_string body >>= fun body ->
      Lwt_mutex.with_lock mutex (fun () ->
        let code, json =
          try
            let next, code, json = Tournament.dispatch !state
              (Cohttp.Request.meth request)
              (Uri.path (Cohttp.Request.uri request)) body in
            (* Pubblicazione atomica dopo aver costruito anche la risposta. *)
            let encoded = Yojson.Safe.to_string json in
            state := next;
            code, encoded
          with Tournament.Error (code, message) ->
            code, Yojson.Safe.to_string (`Assoc [
              "error", `String message; "state", Tournament.json !state
            ])
        in
        let headers = Cohttp.Header.of_list [
          "content-type", "application/json; charset=utf-8";
          "cache-control", "no-store"
        ] in
        Http.respond_string ~headers ~status:(Cohttp.Code.status_of_code code)
          ~body:json ())
    in
    let server = Http.make ~callback () in
    Stack.TCP.listen (Stack.tcp stack) ~port:8080 (Http.listen server);
    Stack.listen stack
end
