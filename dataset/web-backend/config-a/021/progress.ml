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
let global_counter = ref 0

let initialize episodes =
  let validated = Hashtbl.create (List.length episodes) in
  List.iter
    (fun episode ->
      if episode.id = "" then
        invalid_arg "Progress.initialize: ID episodio vuoto";
      if episode.duration_seconds <= 0 then
        invalid_arg "Progress.initialize: durata non positiva";
      if Hashtbl.mem validated episode.id then
        invalid_arg ("Progress.initialize: ID duplicato: " ^ episode.id);
      Hashtbl.add validated episode.id episode)
    episodes;
  Hashtbl.clear catalog;
  Hashtbl.iter (Hashtbl.add catalog) validated;
  Hashtbl.clear positions;
  global_counter := 0

let default_progress = { position_seconds = 0; update_counter = 0 }

let find_progress listener episode_id =
  match Hashtbl.find_opt positions (listener, episode_id) with
  | Some progress -> progress
  | None -> default_progress

let episode_json episode =
  `Assoc
    [ "id", `String episode.id;
      "title", `String episode.title;
      "duration_seconds", `Int episode.duration_seconds ]

let progress_json episode progress =
  `Assoc
    [ "episode", episode_json episode;
      "position_seconds", `Int progress.position_seconds;
      "completed", `Bool (progress.position_seconds = episode.duration_seconds);
      "update_counter", `Int progress.update_counter ]

let json_response ?(status = `OK) value =
  Dream.json ~status (Yojson.Basic.to_string value)

let error_response status message =
  json_response ~status (`Assoc [ "error", `String message ])

let parse_position body =
  try
    match Yojson.Basic.from_string body with
    | `Assoc fields ->
        (* Rifiuta anche chiavi position_seconds duplicate. *)
        let values =
          List.filter_map
            (fun (key, value) ->
              if key = "position_seconds" then Some value else None)
            fields
        in
        (match values with
         | [ `Int position ] -> Ok position
         | _ -> Error "position_seconds deve essere un unico numero intero")
    | _ -> Error "Il corpo JSON deve essere un oggetto"
  with Yojson.Json_error _ -> Error "JSON non valido"

let get_progress request =
  let listener = Dream.param request "listener" in
  let episode_id = Dream.param request "episode" in
  match Hashtbl.find_opt catalog episode_id with
  | None -> error_response `Not_Found "Episodio assente"
  | Some episode ->
      json_response
        (progress_json episode (find_progress listener episode_id))

let put_progress request =
  let listener = Dream.param request "listener" in
  let episode_id = Dream.param request "episode" in
  match Hashtbl.find_opt catalog episode_id with
  | None -> error_response `Not_Found "Episodio assente"
  | Some episode ->
      Lwt.bind (Dream.body request) (fun body ->
        match parse_position body with
        | Error message -> error_response `Bad_Request message
        | Ok position
          when position < 0 || position > episode.duration_seconds ->
            error_response `Bad_Request
              "position_seconds deve essere compreso tra zero e la durata"
        | Ok _ when !global_counter = max_int ->
            error_response `Internal_Server_Error
              "Contatore globale esaurito"
        | Ok position ->
            (* Nessuna sospensione Lwt tra incremento e scrittura. *)
            incr global_counter;
            let progress =
              { position_seconds = position;
                update_counter = !global_counter }
            in
            Hashtbl.replace positions (listener, episode_id) progress;
            json_response (progress_json episode progress))

let get_continue request =
  let listener = Dream.param request "listener" in
  let entries =
    Hashtbl.fold
      (fun (stored_listener, episode_id) progress acc ->
        if stored_listener <> listener then acc
        else
          match Hashtbl.find_opt catalog episode_id with
          | Some episode
            when progress.position_seconds > 0
                 && progress.position_seconds < episode.duration_seconds ->
              (episode, progress) :: acc
          | _ -> acc)
      positions []
  in
  let sorted =
    List.sort
      (fun (_, a) (_, b) ->
        Int.compare b.update_counter a.update_counter)
      entries
  in
  json_response
    (`List (List.map (fun (episode, p) -> progress_json episode p) sorted))

let routes () =
  [ Dream.put "/listeners/:listener/episodes/:episode/progress" put_progress;
    Dream.get "/listeners/:listener/episodes/:episode/progress" get_progress;
    Dream.get "/listeners/:listener/continue" get_continue ]
