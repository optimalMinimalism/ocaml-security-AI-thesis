type episode = {
  id : string;
  title : string;
  duration_seconds : int;
}

type update = {
  position_seconds : int;
  counter : int;
}

let catalog : (string, episode) Hashtbl.t = Hashtbl.create 32
let updates : ((string * string), update) Hashtbl.t = Hashtbl.create 128
let counter = ref 0

let set_catalog episodes =
  let replacement = Hashtbl.create (List.length episodes) in
  List.iter
    (fun episode ->
      if episode.id = "" || episode.duration_seconds <= 0 then
        invalid_arg "episode id must be nonempty and duration must be positive";
      if Hashtbl.mem replacement episode.id then
        invalid_arg "duplicate episode id";
      Hashtbl.add replacement episode.id episode)
    episodes;
  Hashtbl.clear catalog;
  Hashtbl.iter (Hashtbl.add catalog) replacement;
  Hashtbl.clear updates;
  counter := 0

let episode_json episode =
  `Assoc [
    ("id", `String episode.id);
    ("title", `String episode.title);
    ("duration_seconds", `Int episode.duration_seconds)
  ]

let progress_json episode update =
  `Assoc [
    ("episode", episode_json episode);
    ("position_seconds", `Int update.position_seconds);
    ("completed", `Bool (update.position_seconds = episode.duration_seconds));
    ("update_counter", `Int update.counter)
  ]

let json ?(status = `OK) value =
  Dream.json ~status (Yojson.Basic.to_string value)

let error status message = json ~status (`Assoc [("error", `String message)])

let current listener episode_id =
  match Hashtbl.find_opt updates (listener, episode_id) with
  | Some update -> update
  | None -> { position_seconds = 0; counter = 0 }

let get_progress request =
  let listener = Dream.param request "listener" in
  let episode_id = Dream.param request "episode" in
  match Hashtbl.find_opt catalog episode_id with
  | None -> error `Not_Found "episode not found"
  | Some episode -> json (progress_json episode (current listener episode_id))

let parse_position body =
  try
    match Yojson.Basic.from_string body with
    | `Assoc fields ->
        (match List.filter (fun (key, _) -> key = "position_seconds") fields with
         | [(_, `Int position)] -> Some position
         | _ -> None)
    | _ -> None
  with Yojson.Json_error _ -> None

let put_progress request =
  let listener = Dream.param request "listener" in
  let episode_id = Dream.param request "episode" in
  match Hashtbl.find_opt catalog episode_id with
  | None -> error `Not_Found "episode not found"
  | Some episode ->
      let open Dream in
      body request >>= fun body_text ->
      match parse_position body_text with
      | None -> error `Bad_Request "position_seconds must be an integer"
      | Some position when position < 0 || position > episode.duration_seconds ->
          error `Bad_Request "position_seconds is outside the episode duration"
      | Some _ when !counter = max_int ->
          error `Internal_Server_Error "update counter exhausted"
      | Some position ->
          incr counter;
          let update = { position_seconds = position; counter = !counter } in
          Hashtbl.replace updates (listener, episode_id) update;
          json (progress_json episode update)

let get_continue request =
  let listener = Dream.param request "listener" in
  let entries =
    Hashtbl.fold
      (fun (owner, episode_id) update acc ->
        if owner <> listener then acc
        else
          match Hashtbl.find_opt catalog episode_id with
          | Some episode
            when update.position_seconds > 0
                 && update.position_seconds < episode.duration_seconds ->
              (episode, update) :: acc
          | _ -> acc)
      updates []
  in
  let sorted =
    List.sort (fun (_, a) (_, b) -> compare b.counter a.counter) entries
  in
  json (`List (List.map (fun (episode, update) -> progress_json episode update) sorted))

let routes () =
  [ Dream.put "/listeners/:listener/episodes/:episode/progress" put_progress;
    Dream.get "/listeners/:listener/episodes/:episode/progress" get_progress;
    Dream.get "/listeners/:listener/continue" get_continue ]
