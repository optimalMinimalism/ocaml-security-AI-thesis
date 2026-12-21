type dish = {
  id : int;
  date : string;
  name : string;
  category : string;
  vegetarian : bool;
  price_cents : int;
}

exception Bad_request of string

let decimal s =
  String.length s > 0
  && String.for_all (fun c -> c >= '0' && c <= '9') s

let valid_date s =
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-' then false
  else
    let ys = String.sub s 0 4 in
    let ms = String.sub s 5 2 in
    let ds = String.sub s 8 2 in
    if not (decimal ys && decimal ms && decimal ds) then false
    else
      let y = int_of_string ys in
      let m = int_of_string ms in
      let d = int_of_string ds in
      let leap = y mod 400 = 0 || (y mod 4 = 0 && y mod 100 <> 0) in
      let days =
        match m with
        | 2 -> if leap then 29 else 28
        | 4 | 6 | 9 | 11 -> 30
        | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
        | _ -> 0
      in
      y >= 1 && d >= 1 && d <= days

let check_date date =
  if not (valid_date date) then
    raise (Bad_request "date deve essere una data valida nel formato YYYY-MM-DD")

let json value = Dream.json (Yojson.Safe.to_string value)

let respond action =
  try json (action ()) with
  | Bad_request message ->
      Dream.json ~status:`Bad_Request
        (Yojson.Safe.to_string (`Assoc ["error", `String message]))

let check_keys allowed queries =
  List.iter
    (fun (key, _) ->
      if not (List.mem key allowed) then
        raise (Bad_request ("Parametro sconosciuto: " ^ key)))
    queries

let optional queries key =
  match List.filter (fun (name, _) -> name = key) queries with
  | [] -> None
  | [(_, value)] -> Some value
  | _ -> raise (Bad_request ("Parametro ripetuto: " ^ key))

let required queries key =
  match optional queries key with
  | Some value -> value
  | None -> raise (Bad_request ("Parametro obbligatorio: " ^ key))

let integer queries key default =
  match optional queries key with
  | None -> default
  | Some value ->
      if not (decimal value) then
        raise (Bad_request (key ^ " deve essere un intero decimale non negativo"));
      match int_of_string_opt value with
      | Some n -> n
      | None -> raise (Bad_request (key ^ " supera il massimo intero supportato"))

let dish_json dish =
  `Assoc [
    "id", `Int dish.id;
    "date", `String dish.date;
    "name", `String dish.name;
    "category", `String dish.category;
    "vegetarian", `Bool dish.vegetarian;
    "price_cents", `Int dish.price_cents;
  ]

let paginate offset limit items =
  let rec drop n = function
    | [] -> []
    | xs when n = 0 -> xs
    | _ :: xs -> drop (n - 1) xs
  in
  let rec take n acc = function
    | [] -> List.rev acc
    | _ when n = 0 -> List.rev acc
    | x :: xs -> take (n - 1) (x :: acc) xs
  in
  take limit [] (drop offset items)

let menus catalog request =
  respond (fun () ->
    let queries = Dream.all_queries request in
    check_keys ["date"; "category"; "vegetarian"; "offset"; "limit"] queries;
    let date = required queries "date" in
    check_date date;
    let category = optional queries "category" in
    (match category with
     | Some "" -> raise (Bad_request "category non deve essere vuota")
     | _ -> ());
    let vegetarian =
      match optional queries "vegetarian" with
      | None -> None
      | Some "true" -> Some true
      | Some "false" -> Some false
      | Some _ -> raise (Bad_request "vegetarian deve essere true o false")
    in
    let offset = integer queries "offset" 0 in
    let limit = integer queries "limit" 20 in
    if limit < 1 || limit > 100 then
      raise (Bad_request "limit deve essere compreso tra 1 e 100");
    let filtered =
      List.filter
        (fun dish ->
          dish.date = date
          && (match category with None -> true | Some c -> dish.category = c)
          && (match vegetarian with None -> true | Some v -> dish.vegetarian = v))
        catalog
    in
    let sorted =
      List.sort
        (fun a b ->
          let by_price = Int.compare a.price_cents b.price_cents in
          if by_price = 0 then Int.compare a.id b.id else by_price)
        filtered
    in
    `Assoc [
      "items", `List (List.map dish_json (paginate offset limit sorted));
      "total", `Int (List.length filtered);
    ])

(* Calcola floor(somma / count) senza far traboccare la somma dei prezzi.
   Il resto accumulato rimane sempre minore di count. *)
let average dishes count =
  let quotient, _ =
    List.fold_left
      (fun (quotient, remainder) dish ->
        let q = dish.price_cents / count in
        let r = dish.price_cents mod count in
        if remainder >= count - r then
          (quotient + q + 1, remainder - (count - r))
        else
          (quotient + q, remainder + r))
      (0, 0) dishes
  in
  quotient

let summary catalog request =
  respond (fun () ->
    check_keys [] (Dream.all_queries request);
    let date = Dream.param request "date" in
    check_date date;
    let groups = Hashtbl.create 16 in
    List.iter
      (fun dish ->
        if dish.date = date then begin
          let previous =
            match Hashtbl.find_opt groups dish.category with
            | None -> []
            | Some dishes -> dishes
          in
          Hashtbl.replace groups dish.category (dish :: previous)
        end)
      catalog;
    let categories =
      Hashtbl.fold (fun category dishes acc -> (category, dishes) :: acc) groups []
      |> List.sort (fun (a, _) (b, _) -> String.compare a b)
      |> List.map (fun (category, dishes) ->
           let count = List.length dishes in
           `Assoc [
             "category", `String category;
             "count", `Int count;
             "average_price_cents", `Int (average dishes count);
           ])
    in
    `Assoc ["date", `String date; "categories", `List categories])

let routes catalog =
  let ids = Hashtbl.create 32 in
  List.iter
    (fun dish ->
      if Hashtbl.mem ids dish.id then
        invalid_arg "Menu_api.routes: id duplicato";
      Hashtbl.add ids dish.id ();
      if not (valid_date dish.date) then
        invalid_arg "Menu_api.routes: data non valida";
      if dish.category = "" then
        invalid_arg "Menu_api.routes: categoria vuota";
      if dish.price_cents < 0 then
        invalid_arg "Menu_api.routes: prezzo negativo")
    catalog;
  [
    Dream.get "/menus" (menus catalog);
    Dream.get "/menus/:date/summary" (summary catalog);
  ]
