type dish = {
  id : int;
  date : string;
  name : string;
  category : string;
  vegetarian : bool;
  price_cents : int;
}

let digits s start len =
  let rec loop i =
    i = start + len ||
    (s.[i] >= '0' && s.[i] <= '9' && loop (i + 1))
  in
  loop start

let valid_date s =
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-'
     || not (digits s 0 4 && digits s 5 2 && digits s 8 2)
  then false
  else
    let year = int_of_string (String.sub s 0 4) in
    let month = int_of_string (String.sub s 5 2) in
    let day = int_of_string (String.sub s 8 2) in
    let leap = year mod 400 = 0 || (year mod 4 = 0 && year mod 100 <> 0) in
    let days = match month with
      | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
      | 4 | 6 | 9 | 11 -> 30
      | 2 -> if leap then 29 else 28
      | _ -> 0
    in
    year >= 1 && day >= 1 && day <= days

let json_response ?(status = `OK) json =
  Dream.respond ~status ~headers:[("Content-Type", "application/json")]
    (Yojson.Basic.to_string json)

let error message = json_response ~status:`Bad_Request (`Assoc [("error", `String message)])

let dish_json d =
  `Assoc [
    ("id", `Int d.id); ("date", `String d.date); ("name", `String d.name);
    ("category", `String d.category); ("vegetarian", `Bool d.vegetarian);
    ("price_cents", `Int d.price_cents)
  ]

let number s =
  if s = "" || not (digits s 0 (String.length s)) then None
  else int_of_string_opt s

let page offset limit xs =
  let rec skip n = function
    | [] -> []
    | _ :: rest when n > 0 -> skip (n - 1) rest
    | rest -> rest
  in
  let rec take n = function
    | _ when n = 0 -> []
    | [] -> []
    | x :: rest -> x :: take (n - 1) rest
  in
  take limit (skip offset xs)

let list_menus catalog request =
  let query = Dream.all_queries request in
  let allowed = ["date"; "category"; "vegetarian"; "offset"; "limit"] in
  let valid_keys = List.for_all (fun (key, values) -> List.mem key allowed && List.length values = 1) query in
  let get key = match List.assoc_opt key query with Some [value] -> Some value | _ -> None in
  let date = get "date" in
  let category = get "category" in
  let vegetarian = match get "vegetarian" with
    | None -> Some None
    | Some "true" -> Some (Some true)
    | Some "false" -> Some (Some false)
    | Some _ -> None
  in
  let offset = match get "offset" with None -> Some 0 | Some s -> number s in
  let limit = match get "limit" with None -> Some 20 | Some s -> number s in
  match date, category, vegetarian, offset, limit with
  | Some date, category, Some vegetarian, Some offset, Some limit
    when valid_keys && valid_date date && category <> Some "" && limit >= 1 && limit <= 100 ->
      let items = List.filter (fun d ->
        d.date = date && (match category with None -> true | Some c -> d.category = c)
        && (match vegetarian with None -> true | Some v -> d.vegetarian = v)) catalog in
      let items = List.sort (fun a b ->
        let c = Int.compare a.price_cents b.price_cents in
        if c <> 0 then c else Int.compare a.id b.id) items in
      json_response (`Assoc [("items", `List (List.map dish_json (page offset limit items)));
                             ("total", `Int (List.length items))])
  | _ -> error "Invalid query parameters"

let summary catalog request =
  let date = Dream.param request "date" in
  if not (valid_date date) || Dream.all_queries request <> [] then error "Invalid date or query parameters"
  else
    let groups = Hashtbl.create 16 in
    List.iter (fun d ->
      if d.date = date then
        let prices = match Hashtbl.find_opt groups d.category with None -> [] | Some xs -> xs in
        Hashtbl.replace groups d.category (d.price_cents :: prices)) catalog;
    let categories = Hashtbl.fold (fun category prices acc ->
      let count = List.length prices in
      (* Divide each term before summing, then carry remainders without overflow. *)
      let quotient, _ = List.fold_left (fun (q, r) price ->
        let q = q + price / count in
        let rem = price mod count in
        if r >= count - rem then (q + 1, r - (count - rem))
        else (q, r + rem)) (0, 0) prices in
      (category, `Assoc [("category", `String category); ("count", `Int count);
                          ("average_price_cents", `Int quotient)]) :: acc) groups [] in
    let categories = List.sort (fun (a, _) (b, _) -> String.compare a b) categories in
    json_response (`Assoc [("date", `String date); ("categories", `List (List.map snd categories))])

let routes catalog =
  let ids = Hashtbl.create (List.length catalog) in
  List.iter (fun d ->
    if Hashtbl.mem ids d.id || not (valid_date d.date) || d.price_cents < 0 || d.category = "" then
      invalid_arg "Invalid dish catalog";
    Hashtbl.add ids d.id ()) catalog;
  [ Dream.get "/menus" (list_menus catalog);
    Dream.get "/menus/:date/summary" (summary catalog) ]
