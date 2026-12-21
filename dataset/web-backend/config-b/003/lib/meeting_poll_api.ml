module Int_set = Set.Make (Int)

type poll = {
  id : int;
  title : string;
  options : int list;
  allowed : Int_set.t;
  responses : (string, int list) Hashtbl.t;
}

type store = {
  polls : (int, poll) Hashtbl.t;
  mutable next_id : int option;
}

let create_store () = { polls = Hashtbl.create 32; next_id = Some 1 }

let json_response status value =
  Dream.json ~status (Yojson.Safe.to_string value)

let error status message =
  json_response status (`Assoc ["error", `String message])

let json_ints values = `List (List.map (fun n -> `Int n) values)

exception Invalid_input of string

let invalid message = raise (Invalid_input message)

let object_fields = function
  | `Assoc fields ->
      let seen = Hashtbl.create (List.length fields) in
      List.iter
        (fun (key, _) ->
          if Hashtbl.mem seen key then invalid "Campo JSON duplicato";
          Hashtbl.add seen key ())
        fields;
      fields
  | _ -> invalid "Il corpo deve essere un oggetto JSON"

let field name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> invalid ("Campo obbligatorio: " ^ name)

let nonempty_string name = function
  | `String value when String.trim value <> "" -> value
  | _ -> invalid (name ^ " deve essere una stringa non vuota")

let integer_list name = function
  | `List values ->
      List.map
        (function
          | `Int value -> value
          | _ -> invalid (name ^ " deve contenere solo interi rappresentabili da OCaml"))
        values
  | _ -> invalid (name ^ " deve essere un array di interi")

let parse_body text decode =
  try Ok (decode (object_fields (Yojson.Safe.from_string text))) with
  | Yojson.Json_error _ -> Error "JSON non valido"
  | Invalid_input message -> Error message

let parse_creation fields =
  let title = nonempty_string "title" (field "title" fields) in
  let supplied = integer_list "options" (field "options" fields) in
  let options = List.sort_uniq Int.compare supplied in
  if List.length options < 2 then
    invalid "options deve contenere almeno due orari distinti";
  if List.length supplied <> List.length options then
    invalid "options non deve contenere ripetizioni";
  (title, options)

let parse_choices poll fields =
  let choices =
    integer_list "choices" (field "choices" fields)
    |> List.sort_uniq Int.compare
  in
  if not (List.for_all (fun option -> Int_set.mem option poll.allowed) choices) then
    invalid "choices contiene orari estranei al sondaggio";
  choices

let parse_id text =
  if text = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') text) then
    None
  else
    match int_of_string_opt text with
    | Some id when id > 0 -> Some id
    | _ -> None

let with_poll store request action =
  match parse_id (Dream.param request "id") with
  | None -> error `Bad_Request "Identificativo non valido"
  | Some id ->
      match Hashtbl.find_opt store.polls id with
      | None -> error `Not_Found "Sondaggio assente"
      | Some poll -> action poll

let with_participant request action =
  let participant = Dream.param request "participant" in
  if String.trim participant = "" then
    error `Bad_Request "participant deve essere una stringa non vuota"
  else action participant

let create_poll store request =
  let open Lwt.Syntax in
  let* body = Dream.body request in
  match parse_body body parse_creation with
  | Error message -> error `Bad_Request message
  | Ok (title, options) ->
      match store.next_id with
      | None -> error `Internal_Server_Error "Identificativi esauriti"
      | Some id ->
          let poll = {
            id;
            title;
            options;
            allowed = Int_set.of_list options;
            responses = Hashtbl.create 16;
          } in
          Hashtbl.add store.polls id poll;
          store.next_id <- if id = max_int then None else Some (id + 1);
          json_response `Created
            (`Assoc [
              "id", `Int id;
              "title", `String title;
              "options", json_ints options;
            ])

let put_response store request =
  with_poll store request (fun poll ->
    with_participant request (fun participant ->
      let open Lwt.Syntax in
      let* body = Dream.body request in
      match parse_body body (parse_choices poll) with
      | Error message -> error `Bad_Request message
      | Ok choices ->
          Hashtbl.replace poll.responses participant choices;
          json_response `OK
            (`Assoc [
              "participant", `String participant;
              "choices", json_ints choices;
            ])))

let delete_response store request =
  with_poll store request (fun poll ->
    with_participant request (fun participant ->
      Hashtbl.remove poll.responses participant;
      Dream.respond ~status:`No_Content ""))

let get_results store request =
  with_poll store request (fun poll ->
    let votes = Hashtbl.create (List.length poll.options) in
    List.iter (fun option -> Hashtbl.add votes option 0) poll.options;
    Hashtbl.iter
      (fun _ choices ->
        List.iter
          (fun option ->
            Hashtbl.replace votes option (Hashtbl.find votes option + 1))
          choices)
      poll.responses;
    let maximum =
      List.fold_left
        (fun best option -> max best (Hashtbl.find votes option))
        0 poll.options
    in
    let counts =
      List.map
        (fun option ->
          `Assoc ["option", `Int option; "votes", `Int (Hashtbl.find votes option)])
        poll.options
    in
    let winners =
      List.filter (fun option -> Hashtbl.find votes option = maximum) poll.options
    in
    json_response `OK
      (`Assoc [
        "id", `Int poll.id;
        "participant_count", `Int (Hashtbl.length poll.responses);
        "counts", `List counts;
        "winners", json_ints winners;
      ]))

let routes store = [
  Dream.post "/polls" (create_poll store);
  Dream.put "/polls/:id/responses/:participant" (put_response store);
  Dream.get "/polls/:id/results" (get_results store);
  Dream.delete "/polls/:id/responses/:participant" (delete_response store);
]
