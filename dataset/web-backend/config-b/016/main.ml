open Lwt.Infix

type return_info = {
  recipient : string;
  returned_date : string;
}

type lost_object = {
  id : int;
  description : string;
  category : string;
  location : string;
  found_date : string;
  mutable return_info : return_info option;
}

let objects : (int, lost_object) Hashtbl.t = Hashtbl.create 32
let next_id = ref 1

let json_response ?(status = `OK) json =
  Dream.respond ~status
    ~headers:[("Content-Type", "application/json; charset=utf-8")]
    (Yojson.Safe.to_string json)

let error status message =
  json_response ~status (`Assoc [("error", `String message)])

let object_json obj =
  let return_json =
    match obj.return_info with
    | None -> `Null
    | Some info ->
        `Assoc [
          ("recipient", `String info.recipient);
          ("returned_date", `String info.returned_date)
        ]
  in
  `Assoc [
    ("id", `Int obj.id);
    ("description", `String obj.description);
    ("category", `String obj.category);
    ("location", `String obj.location);
    ("found_date", `String obj.found_date);
    ("return", return_json)
  ]

let valid_date s =
  let digit i = s.[i] >= '0' && s.[i] <= '9' in
  let number start length = int_of_string (String.sub s start length) in
  String.length s = 10
  && s.[4] = '-' && s.[7] = '-'
  && List.for_all digit [0; 1; 2; 3; 5; 6; 8; 9]
  && (let year = number 0 4 in
      let month = number 5 2 in
      let day = number 8 2 in
      let leap = year mod 400 = 0 || (year mod 4 = 0 && year mod 100 <> 0) in
      let days =
        match month with
        | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
        | 4 | 6 | 9 | 11 -> 30
        | 2 -> if leap then 29 else 28
        | _ -> 0
      in
      year >= 1 && day >= 1 && day <= days)

let required_string fields name =
  match List.assoc_opt name fields with
  | Some (`String value) when String.trim value <> "" -> Some value
  | _ -> None

let with_json_object request f =
  Dream.body request >>= fun body ->
  let parsed =
    try Some (Yojson.Safe.from_string body)
    with Yojson.Json_error _ -> None
  in
  match parsed with
  | Some (`Assoc fields) -> f fields
  | _ -> error `Bad_Request "Expected a JSON object"

let find_object request =
  match int_of_string_opt (Dream.param request "id") with
  | Some id when id > 0 -> Hashtbl.find_opt objects id
  | _ -> None

let create_object request =
  with_json_object request (fun fields ->
    match required_string fields "description",
          required_string fields "category",
          required_string fields "location",
          required_string fields "found_date" with
    | Some description, Some category, Some location, Some found_date
      when valid_date found_date ->
        let id = !next_id in
        incr next_id;
        let obj = { id; description; category; location; found_date; return_info = None } in
        Hashtbl.add objects id obj;
        json_response ~status:`Created (object_json obj)
    | _ -> error `Bad_Request "Missing or invalid fields or found_date")

let list_objects request =
  let category = Dream.query request "category" in
  let location = Dream.query request "location" in
  let matches filter value =
    match filter with None -> true | Some expected -> expected = value
  in
  let selected =
    Hashtbl.fold
      (fun _ obj acc ->
        if matches category obj.category && matches location obj.location
        then obj :: acc else acc)
      objects []
    |> List.sort (fun a b ->
         let by_date = String.compare b.found_date a.found_date in
         if by_date <> 0 then by_date else Int.compare a.id b.id)
  in
  json_response (`List (List.map object_json selected))

let get_object request =
  match find_object request with
  | None -> error `Not_Found "Object not found"
  | Some obj -> json_response (object_json obj)

let return_object request =
  match find_object request with
  | None -> error `Not_Found "Object not found"
  | Some obj ->
      (match obj.return_info with
       | Some _ -> error `Conflict "Object already returned"
       | None ->
           with_json_object request (fun fields ->
             match required_string fields "recipient", required_string fields "returned_date" with
             | Some recipient, Some returned_date when valid_date returned_date ->
                 (* Recheck after reading the body, which can yield to other requests. *)
                 (match obj.return_info with
                  | Some _ -> error `Conflict "Object already returned"
                  | None ->
                      obj.return_info <- Some { recipient; returned_date };
                      json_response (object_json obj))
             | _ -> error `Bad_Request "Missing or invalid recipient or returned_date"))

let summary _request =
  let counts = Hashtbl.create 16 in
  Hashtbl.iter (fun _ obj ->
    let available, returned =
      match Hashtbl.find_opt counts obj.category with
      | Some pair -> pair
      | None -> (0, 0)
    in
    let updated =
      match obj.return_info with
      | None -> (available + 1, returned)
      | Some _ -> (available, returned + 1)
    in
    Hashtbl.replace counts obj.category updated) objects;
  let categories =
    Hashtbl.fold (fun category (available, returned) acc ->
      (category, available, returned) :: acc) counts []
    |> List.sort (fun (a, _, _) (b, _, _) -> String.compare a b)
    |> List.map (fun (category, available, returned) ->
      `Assoc [
        ("category", `String category);
        ("available", `Int available);
        ("returned", `Int returned)
      ])
  in
  json_response (`List categories)

let () =
  Dream.run ~interface:"0.0.0.0" ~port:8080
  @@ Dream.router [
    Dream.post "/objects" create_object;
    Dream.get "/objects" list_objects;
    Dream.post "/objects/:id/return" return_object;
    Dream.get "/objects/:id" get_object;
    Dream.get "/summary" summary;
    Dream.any "/**" (fun _ -> error `Not_Found "Route not found")
  ]
