type dish = {
  id : int;
  date : string;
  name : string;
  category : string;
  vegetarian : bool;
  price_cents : int;
}

exception Invalid of string

let invalid message = raise (Invalid message)

let is_digit c = c >= '0' && c <= '9'

let valid_date s =
  let digits positions = List.for_all (fun i -> is_digit s.[i]) positions in
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-'
     || not (digits [0; 1; 2; 3; 5; 6; 8; 9]) then false
  else
    let number start length = int_of_string (String.sub s start length) in
    let year = number 0 4 and month = number 5 2 and day = number 8 2 in
    let leap = year mod 400 = 0 || (year mod 4 = 0 && year mod 100 <> 0) in
    let days = match month with
      | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
      | 4 | 6 | 9 | 11 -> 30
      | 2 -> if leap then 29 else 28
      | _ -> 0
    in
    year >= 1 && day >= 1 && day <= days

let require_date s =
  if not (valid_date s) then invalid "Invalid date; expected a valid YYYY-MM-DD date";
  s

let one_query request key =
  match Dream.queries request key with
  | [] -> None
  | [value] -> Some value
  | _ -> invalid ("Repeated query parameter: " ^ key)

let natural name value =
  if value = "" || not (String.for_all is_digit value) then
    invalid ("Invalid " ^ name);
  match int_of_string_opt value with
  | Some n when n >= 0 -> n
  | _ -> invalid ("Invalid " ^ name)

let json_response ?(status = `OK) value =
  Dream.respond ~status ~headers:["Content-Type", "application/json; charset=utf-8"]
    (Yojson.Basic.to_string value)

let error message = json_response ~status:`Bad_Request (`Assoc ["error", `String message])

let dish_json d =
  `Assoc [
    "id", `Int d.id;
    "date", `String d.date;
    "name", `String d.name;
    "category", `String d.category;
    "vegetarian", `Bool d.vegetarian;
    "price_cents", `Int d.price_cents;
  ]

let page offset limit items =
  let rec drop n xs = match n, xs with
    | 0, _ | _, [] -> xs
    | n, _ :: rest -> drop (n - 1) rest
  in
  let rec take n xs = match n, xs with
    | 0, _ | _, [] -> []
    | n, x :: rest -> x :: take (n - 1) rest
  in
  take limit (drop offset items)

let list_menus catalog request =
  try
    let date = match one_query request "date" with
      | None -> invalid "Missing date"
      | Some value -> require_date value
    in
    let category = match one_query request "category" with
      | Some "" -> invalid "Invalid category"
      | value -> value
    in
    let vegetarian = match one_query request "vegetarian" with
      | None -> None
      | Some "true" -> Some true
      | Some "false" -> Some false
      | Some _ -> invalid "Invalid vegetarian; expected true or false"
    in
    let offset = match one_query request "offset" with
      | None -> 0 | Some value -> natural "offset" value
    in
    let limit = match one_query request "limit" with
      | None -> 20 | Some value -> natural "limit" value
    in
    if limit < 1 || limit > 100 then invalid "Invalid limit; expected 1 to 100";
    let matches d =
      d.date = date
      && (match category with None -> true | Some c -> d.category = c)
      && (match vegetarian with None -> true | Some v -> d.vegetarian = v)
    in
    let items = List.filter matches catalog in
    let compare_dishes a b =
      let by_price = Int.compare a.price_cents b.price_cents in
      if by_price <> 0 then by_price else Int.compare a.id b.id
    in
    let sorted = List.sort compare_dishes items in
    json_response (`Assoc [
      "items", `List (List.map dish_json (page offset limit sorted));
      "total", `Int (List.length items);
    ])
  with Invalid message -> error message

(* Calculate floor(sum / count) without overflowing an OCaml int. *)
let average prices =
  let count = List.length prices in
  let quotient, remainder = List.fold_left (fun (q, r) price ->
    let q = q + price / count in
    let part = price mod count in
    if r >= count - part then (q + 1, r - (count - part))
    else (q, r + part)
  ) (0, 0) prices in
  ignore remainder;
  quotient

let summary catalog request =
  try
    let date = require_date (Dream.param request "date") in
    let groups = Hashtbl.create 16 in
    List.iter (fun d ->
      if d.date = date then begin
        let prices = match Hashtbl.find_opt groups d.category with
          | None -> [] | Some xs -> xs
        in
        Hashtbl.replace groups d.category (d.price_cents :: prices)
      end
    ) catalog;
    let categories = Hashtbl.fold (fun category prices acc ->
      (category, prices) :: acc
    ) groups [] |> List.sort (fun (a, _) (b, _) -> String.compare a b) in
    let categories = List.map (fun (category, prices) ->
      `Assoc [
        "category", `String category;
        "count", `Int (List.length prices);
        "average_price_cents", `Int (average prices);
      ]
    ) categories in
    json_response (`Assoc ["date", `String date; "categories", `List categories])
  with Invalid message -> error message

let routes catalog =
  let ids = Hashtbl.create (List.length catalog) in
  List.iter (fun d ->
    if Hashtbl.mem ids d.id then invalid_arg "Duplicate dish id";
    if not (valid_date d.date) then invalid_arg "Invalid dish date";
    if d.price_cents < 0 then invalid_arg "Negative dish price";
    if d.category = "" then invalid_arg "Empty dish category";
    Hashtbl.add ids d.id ()
  ) catalog;
  [
    Dream.get "/menus" (list_menus catalog);
    Dream.get "/menus/:date/summary" (summary catalog);
  ]
