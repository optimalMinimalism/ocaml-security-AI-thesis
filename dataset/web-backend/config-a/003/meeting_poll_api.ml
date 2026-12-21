module Int_set = Set.Make (Int)

 type poll = {
  id : int;
  title : string;
  options : int list;
  option_set : Int_set.t;
  responses : (string, int list) Hashtbl.t;
}

type store = {
  polls : (int, poll) Hashtbl.t;
  mutable next_id : int option;
}

let create_store () = { polls = Hashtbl.create 32; next_id = Some 1 }

exception Invalid_input of string

let invalid message = raise (Invalid_input message)

let json status value =
  Dream.json ~status (Yojson.Safe.to_string value)

let error status message =
  json status (`Assoc [ ("error", `String message) ])

let protect action =
  try action () with
  | Invalid_input message -> error `Bad_Request message

let integer_json n = `Int n
let integers_json xs = `List (List.map integer_json xs)

let parse_json body =
  try Yojson.Safe.from_string body with
  | Yojson.Json_error _ -> invalid "JSON non valido"

let object_fields = function
  | `Assoc fields -> fields
  | _ -> invalid "Il corpo JSON deve essere un oggetto"

let field name fields =
  match List.filter (fun (key, _) -> key = name) fields with
  | [ (_, value) ] -> value
  | [] -> invalid ("Campo mancante: " ^ name)
  | _ -> invalid ("Campo duplicato: " ^ name)

let nonempty_string name = function
  | `String value when String.trim value <> "" -> value
  | _ -> invalid (name ^ " deve essere una stringa non vuota")

let integer = function
  | `Int n -> n
  | `Intlit text ->
      (match int_of_string_opt text with
       | Some n -> n
       | None -> invalid "Intero fuori dall'intervallo supportato da OCaml")
  | _ -> invalid "Gli orari devono essere interi Unix"

let integer_array = function
  | `List values -> List.map integer values
  | _ -> invalid "Il campo deve essere un array di interi"

let sorted_unique values =
  Int_set.elements (Int_set.of_list values)

let parse_id request =
  let text = Dream.param request "id" in
  if text = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') text)
  then invalid "Identificativo non valido";
  match int_of_string_opt text with
  | Some id when id > 0 -> id
  | _ -> invalid "Identificativo non valido"

let participant request =
  nonempty_string "participant" (`String (Dream.param request "participant"))

let with_poll store request action =
  let id = parse_id request in
  match Hashtbl.find_opt store.polls id with
  | None -> error `Not_Found "Sondaggio assente"
  | Some poll -> action poll

let create_poll store request =
  Lwt.bind (Dream.body request) (fun body ->
    protect (fun () ->
      let fields = object_fields (parse_json body) in
      let title = nonempty_string "title" (field "title" fields) in
      let supplied_options = integer_array (field "options" fields) in
      let options = sorted_unique supplied_options in
      if List.length options < 2 then
        invalid "Sono richiesti almeno due orari distinti";
      if List.length supplied_options <> List.length options then
        invalid "options non deve contenere duplicati";
      match store.next_id with
      | None -> error `Service_Unavailable "Identificativi esauriti"
      | Some id ->
          let poll = {
            id;
            title;
            options;
            option_set = Int_set.of_list options;
            responses = Hashtbl.create 16;
          } in
          store.next_id <- (if id = max_int then None else Some (id + 1));
          Hashtbl.add store.polls id poll;
          json `Created (`Assoc [
            ("id", `Int id);
            ("title", `String title);
            ("options", integers_json options);
          ])))

let put_response store request =
  protect (fun () ->
    let name = participant request in
    with_poll store request (fun poll ->
      Lwt.bind (Dream.body request) (fun body ->
        protect (fun () ->
          let fields = object_fields (parse_json body) in
          let choices = sorted_unique (integer_array (field "choices" fields)) in
          if not (List.for_all (fun choice -> Int_set.mem choice poll.option_set) choices)
          then invalid "choices contiene orari estranei al sondaggio";
          Hashtbl.replace poll.responses name choices;
          json `OK (`Assoc [
            ("participant", `String name);
            ("choices", integers_json choices);
          ])))))

let delete_response store request =
  protect (fun () ->
    let name = participant request in
    with_poll store request (fun poll ->
      Hashtbl.remove poll.responses name;
      Dream.respond ~status:`No_Content ""))

let results store request =
  protect (fun () ->
    with_poll store request (fun poll ->
      let votes = Hashtbl.create (List.length poll.options) in
      List.iter (fun option -> Hashtbl.add votes option 0) poll.options;
      Hashtbl.iter (fun _ choices ->
        List.iter (fun option ->
          Hashtbl.replace votes option (Hashtbl.find votes option + 1)
        ) choices
      ) poll.responses;
      let maximum = List.fold_left (fun current option ->
        max current (Hashtbl.find votes option)
      ) 0 poll.options in
      let winners = List.filter (fun option ->
        Hashtbl.find votes option = maximum
      ) poll.options in
      let counts = List.map (fun option ->
        `Assoc [
          ("option", `Int option);
          ("votes", `Int (Hashtbl.find votes option));
        ]
      ) poll.options in
      json `OK (`Assoc [
        ("id", `Int poll.id);
        ("participant_count", `Int (Hashtbl.length poll.responses));
        ("counts", `List counts);
        ("winners", integers_json winners);
      ])))

let routes store =
  let missing_participant _ = error `Bad_Request "participant deve essere non vuoto" in
  [
    Dream.post "/polls" (create_poll store);
    Dream.put "/polls/:id/responses/:participant" (put_response store);
    Dream.delete "/polls/:id/responses/:participant" (delete_response store);
    Dream.put "/polls/:id/responses" missing_participant;
    Dream.put "/polls/:id/responses/" missing_participant;
    Dream.delete "/polls/:id/responses" missing_participant;
    Dream.delete "/polls/:id/responses/" missing_participant;
    Dream.get "/polls/:id/results" (results store);
    Dream.any "/**" (fun _ -> error `Not_Found "Risorsa assente");
  ]
