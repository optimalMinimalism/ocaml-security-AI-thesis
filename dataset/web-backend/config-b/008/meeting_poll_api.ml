type poll = {
  id : int;
  title : string;
  options : int list;
  responses : (string, int list) Hashtbl.t;
}

type store = {
  polls : (int, poll) Hashtbl.t;
  mutable next_id : int;
}

let create_store () = { polls = Hashtbl.create 32; next_id = 1 }

let json_response ?(status = `OK) json =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")]
    (Yojson.Safe.to_string json)

let error status message =
  json_response ~status (`Assoc [("error", `String message)])

let field name fields =
  match List.filter (fun (key, _) -> key = name) fields with
  | [(_, value)] -> Some value
  | _ -> None

let int_list = function
  | `List values ->
      let rec collect acc = function
        | [] -> Some (List.rev acc)
        | `Int n :: rest -> collect (n :: acc) rest
        | _ -> None
      in
      collect [] values
  | _ -> None

let int_array values = `List (List.map (fun n -> `Int n) values)

let parse_body request =
  let open Lwt.Infix in
  Dream.body request >|= fun body ->
  try Some (Yojson.Safe.from_string body) with
  | Yojson.Json_error _ -> None

let parse_id request =
  let raw = Dream.param request "id" in
  let valid =
    String.length raw > 0 &&
    String.for_all (fun c -> c >= '0' && c <= '9') raw
  in
  if not valid then None
  else match int_of_string_opt raw with
    | Some id when id > 0 -> Some id
    | _ -> None

let with_poll store request f =
  match parse_id request with
  | None -> error `Bad_Request "Invalid poll identifier"
  | Some id ->
      match Hashtbl.find_opt store.polls id with
      | None -> error `Not_Found "Poll not found"
      | Some poll -> f poll

let create_poll store request =
  let open Lwt.Infix in
  parse_body request >>= function
  | Some (`Assoc fields) ->
      (match field "title" fields, field "options" fields with
       | Some (`String title), Some options_json when String.length title > 0 ->
           (match int_list options_json with
            | Some options ->
                let sorted = List.sort_uniq compare options in
                if List.length options < 2 || List.length sorted <> List.length options then
                  error `Bad_Request "Options must contain at least two distinct integers"
                else if store.next_id = max_int then
                  error `Internal_Server_Error "Poll identifiers exhausted"
                else
                  let id = store.next_id in
                  store.next_id <- id + 1;
                  let poll = { id; title; options = sorted; responses = Hashtbl.create 16 } in
                  Hashtbl.add store.polls id poll;
                  json_response ~status:`Created
                    (`Assoc [("id", `Int id); ("title", `String title);
                             ("options", int_array sorted)])
            | None -> error `Bad_Request "Options must be an array of integers")
       | _ -> error `Bad_Request "Invalid title or options")
  | _ -> error `Bad_Request "Invalid JSON object"

let put_response store request =
  with_poll store request (fun poll ->
    let participant = Dream.param request "participant" in
    if String.length participant = 0 then error `Bad_Request "Invalid participant"
    else
      let open Lwt.Infix in
      parse_body request >>= function
      | Some (`Assoc fields) ->
          (match field "choices" fields with
           | Some json ->
               (match int_list json with
                | Some choices ->
                    let choices = List.sort_uniq compare choices in
                    if not (List.for_all (fun choice -> List.mem choice poll.options) choices) then
                      error `Bad_Request "Choice is not an option in this poll"
                    else begin
                      Hashtbl.replace poll.responses participant choices;
                      json_response (`Assoc [("participant", `String participant);
                                             ("choices", int_array choices)])
                    end
                | None -> error `Bad_Request "Choices must be an array of integers")
           | None -> error `Bad_Request "Missing or duplicate choices")
      | _ -> error `Bad_Request "Invalid JSON object")

let delete_response store request =
  with_poll store request (fun poll ->
    let participant = Dream.param request "participant" in
    if String.length participant = 0 then error `Bad_Request "Invalid participant"
    else begin
      Hashtbl.remove poll.responses participant;
      Dream.respond ~status:`No_Content ""
    end)

let results store request =
  with_poll store request (fun poll ->
    let counts = List.map (fun option ->
      let votes = Hashtbl.fold (fun _ choices total ->
        if List.mem option choices then total + 1 else total
      ) poll.responses 0 in
      (option, votes)
    ) poll.options in
    let maximum = List.fold_left (fun maximum (_, votes) -> max maximum votes) 0 counts in
    let winners = List.filter_map (fun (option, votes) ->
      if votes = maximum then Some option else None
    ) counts in
    let count_json = List.map (fun (option, votes) ->
      `Assoc [("option", `Int option); ("votes", `Int votes)]
    ) counts in
    json_response (`Assoc [("id", `Int poll.id);
                           ("participant_count", `Int (Hashtbl.length poll.responses));
                           ("counts", `List count_json);
                           ("winners", int_array winners)]))

let routes store = [
  Dream.post "/polls" (create_poll store);
  Dream.put "/polls/:id/responses/:participant" (put_response store);
  Dream.get "/polls/:id/results" (results store);
  Dream.delete "/polls/:id/responses/:participant" (delete_response store);
  Dream.put "/polls/:id/responses/" (fun _ -> error `Bad_Request "Invalid participant");
  Dream.delete "/polls/:id/responses/" (fun _ -> error `Bad_Request "Invalid participant");
]
