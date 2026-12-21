open Lwt.Infix

type player = { id : int; name : string; mutable points : int; mutable byes : int }
type outcome = First | Second | Draw
type game = { id : int; first : int; second : int; mutable outcome : outcome option }
type round = { number : int; bye : int option; games : game list }
type phase = Preparation | Open | Closed | Finished

type state = {
  total_rounds : int;
  mutable phase : phase;
  mutable players : player list;
  mutable rounds : round list;
  mutable next_player : int;
  mutable next_match : int;
}

let phase_string = function
  | Preparation -> "preparation" | Open -> "round_open"
  | Closed -> "round_closed" | Finished -> "finished"

let outcome_string = function First -> "first" | Second -> "second" | Draw -> "draw"
let int n = `Int n
let option f = function None -> `Null | Some x -> f x
let player s id = List.find (fun p -> p.id = id) s.players
let current s = List.hd (List.rev s.rounds)

let contribution r id =
  let bye = if r.bye = Some id then 3 else 0 in
  List.fold_left (fun sum g ->
    sum + (match g.outcome with
      | Some First when g.first = id -> 3
      | Some Second when g.second = id -> 3
      | Some Draw when g.first = id || g.second = id -> 1
      | _ -> 0)) bye r.games

let provisional s id =
  match s.phase with Open -> contribution (current s) id | _ -> 0

let ranking s =
  List.sort (fun a b ->
    let c = compare (b.points + provisional s b.id) (a.points + provisional s a.id) in
    if c <> 0 then c else compare a.id b.id) s.players

let json_player p =
  `Assoc ["id", int p.id; "name", `String p.name]

let json_game g =
  `Assoc ["id", int g.id; "first", int g.first; "second", int g.second;
          "outcome", option (fun x -> `String (outcome_string x)) g.outcome]

let json_round r =
  `Assoc ["number", int r.number; "bye", option int r.bye;
          "matches", `List (List.map json_game r.games)]

let json_state s =
  `Assoc [
    "phase", `String (phase_string s.phase);
    "round", int (List.length s.rounds);
    "total_rounds", int s.total_rounds;
    "players", `List (List.map json_player s.players);
    "rounds", `List (List.map json_round s.rounds);
    "standings", `List (List.map (fun p ->
      `Assoc ["id", int p.id; "name", `String p.name; "points", int p.points;
              "provisional_points", int (provisional s p.id); "byes", int p.byes]) (ranking s))
  ]

let make_round s =
  let sorted = ranking s in
  let bye =
    if List.length sorted mod 2 = 0 then None
    else
      let minimum = List.fold_left (fun n p -> min n p.byes) max_int sorted in
      Some (List.find (fun p -> p.byes = minimum) (List.rev sorted)).id
  in
  let remaining = List.filter (fun p -> Some p.id <> bye) sorted in
  let rec pairs = function
    | a :: b :: rest ->
        let id = s.next_match in
        s.next_match <- id + 1;
        { id; first = a.id; second = b.id; outcome = None } :: pairs rest
    | [] -> []
    | _ -> assert false
  in
  let r = { number = List.length s.rounds + 1; bye; games = pairs remaining } in
  s.rounds <- s.rounds @ [r];
  s.phase <- Open

let apply_round s sign r =
  List.iter (fun p -> p.points <- p.points + sign * contribution r p.id) s.players;
  match r.bye with None -> () | Some id ->
    let p = player s id in p.byes <- p.byes + sign

let result code fields s = (code, `Assoc (fields @ ["state", json_state s]))
let error code message = (code, `Assoc ["error", `String message])
let bad () = error 400 "invalid request"
let conflict () = error 409 "operation incompatible with current phase"
let missing () = error 404 "identifier not found"

let positive_id text =
  match int_of_string_opt text with Some n when n > 0 -> Some n | _ -> None

let field name body =
  try match Yojson.Safe.from_string body with
    | `Assoc fields -> List.assoc_opt name fields
    | _ -> None
  with Yojson.Json_error _ -> None

let handle s meth path body =
  match meth, path with
  | `GET, ["state"] -> (200, json_state s)
  | `POST, ["players"] ->
      (match field "name" body with
       | Some (`String name) when String.trim name <> "" ->
           if s.phase <> Preparation then conflict () else
           let id = s.next_player in
           s.next_player <- id + 1;
           s.players <- s.players @ [{ id; name; points = 0; byes = 0 }];
           result 201 ["id", int id] s
       | _ -> bad ())
  | `DELETE, ["players"; text] ->
      (match positive_id text with
       | None -> bad ()
       | Some id ->
           if not (List.exists (fun p -> p.id = id) s.players) then missing ()
           else if s.phase <> Preparation then conflict ()
           else (s.players <- List.filter (fun p -> p.id <> id) s.players; result 200 [] s))
  | `POST, ["start"] ->
      if s.phase <> Preparation then conflict ()
      else if List.length s.players < 2 then conflict ()
      else (make_round s; result 200 [] s)
  | `POST, ["rounds"; "next"] ->
      if s.phase <> Closed then conflict ()
      else (make_round s; result 200 [] s)
  | `PUT, ["matches"; text; "result"] ->
      (match positive_id text, field "outcome" body with
       | None, _ -> bad ()
       | _, (None | Some (`Null)) -> bad ()
       | Some id, Some value ->
           let outcome = match value with
             | `String "first" -> Some First | `String "second" -> Some Second
             | `String "draw" -> Some Draw | _ -> None in
           (match outcome with
            | None -> bad ()
            | Some outcome ->
                let found = List.concat_map (fun r -> r.games) s.rounds
                            |> List.find_opt (fun g -> g.id = id) in
                match found with
                | None -> missing ()
                | Some g ->
                    if s.phase <> Open || not (List.exists (fun x -> x.id = id) (current s).games)
                    then conflict ()
                    else (g.outcome <- Some outcome; result 200 [] s)))
  | `POST, ["rounds"; "close"] ->
      if s.phase <> Open then conflict ()
      else let r = current s in
        if List.exists (fun g -> g.outcome = None) r.games then conflict ()
        else (apply_round s 1 r;
              s.phase <- if r.number = s.total_rounds then Finished else Closed;
              result 200 [] s)
  | `POST, ["rounds"; "reopen"] ->
      if s.phase <> Closed && s.phase <> Finished then conflict ()
      else (apply_round s (-1) (current s); s.phase <- Open; result 200 [] s)
  | _ -> missing ()

module Main (Stack : Mirage_stack.V4V6) = struct
  module Server = Cohttp_mirage.Server.Make (Stack.TCP)

  let start stack =
    let total_rounds =
      match Sys.getenv_opt "TOTAL_ROUNDS" with
      | Some value -> (match int_of_string_opt value with Some n when n > 0 -> n | _ -> invalid_arg "TOTAL_ROUNDS must be a positive integer")
      | None -> 2
    in
    let state = { total_rounds; phase = Preparation; players = []; rounds = [];
                  next_player = 1; next_match = 1 } in
    let lock = Lwt_mutex.create () in
    let callback _conn request body =
      Cohttp_lwt.Body.to_string body >>= fun body ->
      Lwt_mutex.with_lock lock (fun () ->
        let uri = Cohttp.Request.uri request in
        let path = Uri.path uri |> String.split_on_char '/' |> List.filter ((<>) "") in
        let code, json = handle state (Cohttp.Request.meth request) path body in
        let text = Yojson.Safe.to_string json in
        Lwt.return (code, text)) >>= fun (code, text) ->
      let headers = Cohttp.Header.init_with "content-type" "application/json" in
      Server.respond_string ~headers ~status:(Cohttp.Code.status_of_code code) ~body:text ()
    in
    let server = Server.make ~callback () in
    Server.listen (Stack.tcp stack) ~port:8080 server
end
