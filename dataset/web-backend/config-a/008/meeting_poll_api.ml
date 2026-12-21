type poll = {
  id : int;
  title : string;
  options : int list;
  responses : (string, int list) Hashtbl.t;
}

type store = { polls : (int, poll) Hashtbl.t; mutable next_id : int }

let create_store () = { polls = Hashtbl.create 32; next_id = 1 }

let json status value =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")] (Yojson.Safe.to_string value)

let error status message = json status (`Assoc [("error", `String message)])
let bad () = error `Bad_Request "Invalid request"
let missing () = error `Not_Found "Poll not found"
let int_json n = `Int n
let ints_json xs = `List (List.map int_json xs)
let sorted_unique xs = List.sort_uniq Int.compare xs

let parse_int_list = function
  | `List values ->
      let rec loop acc = function
        | [] -> Some (List.rev acc)
        | `Int n :: rest -> loop (n :: acc) rest
        | _ -> None
      in loop [] values
  | _ -> None

let field name = function
  | `Assoc fields -> List.assoc_opt name fields
  | _ -> None

let parse_body request f =
  let open Dream in
  let* body = body request in
  match (try Some (Yojson.Safe.from_string body) with Yojson.Json_error _ -> None) with
  | None -> bad ()
  | Some value -> f value

let poll_id request =
  let s = Dream.param request "id" in
  if String.length s = 0 || not (String.for_all (fun c -> c >= '0' && c <= '9') s)
  then None
  else match int_of_string_opt s with Some n when n > 0 -> Some n | _ -> None

let with_poll store request f =
  match poll_id request with
  | None -> bad ()
  | Some id ->
      match Hashtbl.find_opt store.polls id with
      | None -> missing ()
      | Some poll -> f poll

let create store request =
  parse_body request (fun value ->
    match field "title" value, field "options" value with
    | Some (`String title), Some options when String.length title > 0 ->
        (match parse_int_list options with
         | Some xs when List.length xs >= 2 && List.length (sorted_unique xs) = List.length xs ->
             let id = store.next_id in
             store.next_id <- id + 1;
             let options = sorted_unique xs in
             let poll = { id; title; options; responses = Hashtbl.create 16 } in
             Hashtbl.add store.polls id poll;
             json `Created (`Assoc [("id", `Int id); ("title", `String title); ("options", ints_json options)])
         | _ -> bad ())
    | _ -> bad ())

let put store request =
  let participant = Dream.param request "participant" in
  if participant = "" then bad () else
  with_poll store request (fun poll ->
    parse_body request (fun value ->
      match field "choices" value with
      | Some choices ->
          (match parse_int_list choices with
           | Some xs when List.for_all (fun x -> List.mem x poll.options) xs ->
               let choices = sorted_unique xs in
               Hashtbl.replace poll.responses participant choices;
               json `OK (`Assoc [("participant", `String participant); ("choices", ints_json choices)])
           | _ -> bad ())
      | None -> bad ()))

let delete store request =
  let participant = Dream.param request "participant" in
  if participant = "" then bad () else
  with_poll store request (fun poll ->
    Hashtbl.remove poll.responses participant;
    Dream.respond ~status:`No_Content "")

let results store request =
  with_poll store request (fun poll ->
    let counts = List.map (fun option ->
      let votes = Hashtbl.fold (fun _ choices total ->
        if List.mem option choices then total + 1 else total) poll.responses 0 in
      (option, votes)) poll.options in
    let maximum = List.fold_left (fun m (_, votes) -> max m votes) 0 counts in
    let winners = List.filter_map (fun (option, votes) ->
      if votes = maximum then Some option else None) counts in
    let counts_json = List.map (fun (option, votes) ->
      `Assoc [("option", `Int option); ("votes", `Int votes)]) counts in
    json `OK (`Assoc [("id", `Int poll.id);
                     ("participant_count", `Int (Hashtbl.length poll.responses));
                     ("counts", `List counts_json);
                     ("winners", ints_json winners)]))

let routes store = [
  Dream.post "/polls" (create store);
  Dream.put "/polls/:id/responses/:participant" (put store);
  Dream.delete "/polls/:id/responses/:participant" (delete store);
  Dream.get "/polls/:id/results" (results store);
]
