type episode = {
  id : string;
  title : string;
  duration_seconds : int;
}

type progress = {
  position_seconds : int;
  update_counter : int;
}

let catalog : (string, episode) Hashtbl.t = Hashtbl.create 32
let positions : ((string * string), progress) Hashtbl.t = Hashtbl.create 128
let counter = ref 0

let initialize episodes =
  let validated = Hashtbl.create (List.length episodes) in
  List.iter
    (fun episode ->
      if episode.id = "" then invalid_arg "Identificativo episodio vuoto";
      if episode.duration_seconds <= 0 then
        invalid_arg "La durata deve essere positiva";
      if Hashtbl.mem validated episode.id then
        invalid_arg ("Identificativo duplicato: " ^ episode.id);
      Hashtbl.add validated episode.id episode)
    episodes;
  Hashtbl.clear catalog;
  Hashtbl.iter (Hashtbl.add catalog) validated;
  Hashtbl.clear positions;
  counter := 0

let json ?(status = `OK) value =
  Dream.json ~status (Yojson.Basic.to_string value)

let error status message =
  json ~status (`Assoc ["error", `String message])

let episode_json episode =
  `Assoc [
    "id", `String episode.id;
    "title", `String episode.title;
    "duration_seconds", `Int episode.duration_seconds;
  ]

let progress_json episode progress =
  `Assoc [
    "episode", episode_json episode;
    "position_seconds", `Int progress.position_seconds;
    "completed", `Bool (progress.position_seconds = episode.duration_seconds);
    "update_counter", `Int progress.update_counter;
  ]

let current listener episode_id =
  match Hashtbl.find_opt positions (listener, episode_id) with
  | Some progress -> progress
  | None -> { position_seconds = 0; update_counter = 0 }

let parse_position body =
  try
    match Yojson.Basic.from_string body with
    | `Assoc fields ->
        let values =
          List.filter_map
            (fun (key, value) ->
              if key = "position_seconds" then Some value else None)
            fields
        in
        (match values with
         | [`Int position] -> Ok position
         | _ -> Error "position_seconds deve essere un unico intero JSON")
    | _ -> Error "Il corpo deve essere un oggetto JSON"
  with Yojson.Json_error _ -> Error "JSON non valido"

let get_progress request =
  let listener = Dream.param request "listener" in
  let episode_id = Dream.param request "episode" in
  match Hashtbl.find_opt catalog episode_id with
  | None -> error `Not_Found "Episodio assente"
  | Some episode -> json (progress_json episode (current listener episode_id))

let put_progress request =
  let listener = Dream.param request "listener" in
  let episode_id = Dream.param request "episode" in
  match Hashtbl.find_opt catalog episode_id with
  | None -> error `Not_Found "Episodio assente"
  | Some episode ->
      Lwt.bind (Dream.body request) (fun body ->
        match parse_position body with
        | Error message -> error `Bad_Request message
        | Ok position when position < 0 || position > episode.duration_seconds ->
            error `Bad_Request "Posizione fuori dall'intervallo [0, durata]"
        | Ok position ->
            if !counter = max_int then
              error `Internal_Server_Error "Contatore globale esaurito"
            else begin
              (* Nessuna sospensione tra incremento e registrazione. *)
              incr counter;
              let progress = {
                position_seconds = position;
                update_counter = !counter;
              } in
              Hashtbl.replace positions (listener, episode_id) progress;
              json (progress_json episode progress)
            end)

let get_continue request =
  let listener = Dream.param request "listener" in
  let entries =
    Hashtbl.fold
      (fun (owner, episode_id) progress entries ->
        if owner <> listener then entries
        else
          match Hashtbl.find_opt catalog episode_id with
          | Some episode
            when progress.position_seconds > 0
              && progress.position_seconds < episode.duration_seconds ->
              (episode, progress) :: entries
          | _ -> entries)
      positions []
    |> List.sort (fun (_, a) (_, b) ->
         Int.compare b.update_counter a.update_counter)
  in
  json (`List (List.map (fun (episode, progress) ->
    progress_json episode progress) entries))

let routes () = [
  Dream.put "/listeners/:listener/episodes/:episode/progress" put_progress;
  Dream.get "/listeners/:listener/episodes/:episode/progress" get_progress;
  Dream.get "/listeners/:listener/continue" get_continue;
]
