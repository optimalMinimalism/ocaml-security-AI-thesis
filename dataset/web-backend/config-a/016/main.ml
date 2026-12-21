open Lwt.Infix

type return_info = { recipient : string; returned_date : string }
type item = {
  id : int;
  description : string;
  category : string;
  location : string;
  found_date : string;
  mutable return_info : return_info option;
}

let items : (int, item) Hashtbl.t = Hashtbl.create 32
let next_id = ref 1

let valid_date s =
  let digit i = s.[i] >= '0' && s.[i] <= '9' in
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-'
     || not (List.for_all digit [0; 1; 2; 3; 5; 6; 8; 9]) then false
  else
    let n start len = int_of_string (String.sub s start len) in
    let y, m, d = n 0 4, n 5 2, n 8 2 in
    let leap = y mod 400 = 0 || (y mod 4 = 0 && y mod 100 <> 0) in
    let days = match m with
      | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
      | 4 | 6 | 9 | 11 -> 30
      | 2 -> if leap then 29 else 28
      | _ -> 0
    in
    y >= 1 && d >= 1 && d <= days

let item_json x =
  let returned = match x.return_info with
    | None -> `Null
    | Some r -> `Assoc ["recipient", `String r.recipient;
                        "returned_date", `String r.returned_date]
  in
  `Assoc ["id", `Int x.id; "description", `String x.description;
          "category", `String x.category; "location", `String x.location;
          "found_date", `String x.found_date; "return", returned]

let respond ?(status = `OK) json =
  Dream.json ~status (Yojson.Safe.to_string json)

let error status message = respond ~status (`Assoc ["error", `String message])

let field json name =
  match json with
  | `Assoc fields -> (match List.assoc_opt name fields with
      | Some (`String s) when String.trim s <> "" -> Some s
      | _ -> None)
  | _ -> None

let parse_body request =
  Dream.body request >|= fun body ->
  try Some (Yojson.Safe.from_string body) with Yojson.Json_error _ -> None

let find_item request =
  match int_of_string_opt (Dream.param request "id") with
  | Some id -> Hashtbl.find_opt items id
  | None -> None

let create request =
  parse_body request >>= function
  | None -> error `Bad_Request "JSON non valido"
  | Some json ->
    match field json "description", field json "category", field json "location", field json "found_date" with
    | Some description, Some category, Some location, Some found_date when valid_date found_date ->
      let id = !next_id in
      incr next_id;
      let x = { id; description; category; location; found_date; return_info = None } in
      Hashtbl.add items id x;
      respond ~status:`Created (item_json x)
    | _ -> error `Bad_Request "Campi mancanti o data non valida"

let list_objects request =
  let category = Dream.query request "category" in
  let location = Dream.query request "location" in
  let matches filter value = match filter with None -> true | Some s -> s = value in
  let xs = Hashtbl.fold (fun _ x acc ->
    if matches category x.category && matches location x.location then x :: acc else acc
  ) items [] in
  let xs = List.sort (fun a b ->
    let c = String.compare b.found_date a.found_date in
    if c <> 0 then c else Int.compare a.id b.id
  ) xs in
  respond (`List (List.map item_json xs))

let get_object request =
  match find_item request with
  | None -> error `Not_Found "Oggetto non trovato"
  | Some x -> respond (item_json x)

let return_object request =
  match find_item request with
  | None -> error `Not_Found "Oggetto non trovato"
  | Some x ->
    parse_body request >>= fun json ->
    (* Recheck after reading the body, which can yield to another request. *)
    match x.return_info, json with
    | Some _, _ -> error `Conflict "Oggetto già restituito"
    | None, Some json ->
      (match field json "recipient", field json "returned_date" with
       | Some recipient, Some returned_date when valid_date returned_date ->
         x.return_info <- Some { recipient; returned_date };
         respond (item_json x)
       | _ -> error `Bad_Request "Campi mancanti o data non valida")
    | None, None -> error `Bad_Request "JSON non valido"

let summary _request =
  let counts = Hashtbl.create 16 in
  Hashtbl.iter (fun _ x ->
    let available, returned = match Hashtbl.find_opt counts x.category with
      | None -> 0, 0 | Some pair -> pair in
    let pair = match x.return_info with
      | None -> available + 1, returned | Some _ -> available, returned + 1 in
    Hashtbl.replace counts x.category pair
  ) items;
  let rows = Hashtbl.fold (fun category (available, returned) acc ->
    (category, available, returned) :: acc
  ) counts [] |> List.sort (fun (a, _, _) (b, _, _) -> String.compare a b) in
  respond (`List (List.map (fun (category, available, returned) ->
    `Assoc ["category", `String category; "available", `Int available; "returned", `Int returned]
  ) rows))

let () =
  Dream.run ~port:8080
  @@ Dream.router [
    Dream.post "/objects" create;
    Dream.get "/objects" list_objects;
    Dream.post "/objects/:id/return" return_object;
    Dream.get "/objects/:id" get_object;
    Dream.get "/summary" summary;
  ]
