type dish = {
  id : int;
  date : string;
  name : string;
  category : string;
  vegetarian : bool;
  price_cents : int;
}

let digits s =
  String.length s > 0 &&
  String.for_all (fun c -> c >= '0' && c <= '9') s

let valid_date s =
  if String.length s <> 10 || s.[4] <> '-' || s.[7] <> '-' then false
  else
    let ys = String.sub s 0 4 in
    let ms = String.sub s 5 2 in
    let ds = String.sub s 8 2 in
    if not (digits ys && digits ms && digits ds) then false
    else
      let y = int_of_string ys in
      let m = int_of_string ms in
      let d = int_of_string ds in
      let leap = y mod 400 = 0 || (y mod 4 = 0 && y mod 100 <> 0) in
      let days = match m with
        | 2 -> if leap then 29 else 28
        | 4 | 6 | 9 | 11 -> 30
        | 1 | 3 | 5 | 7 | 8 | 10 | 12 -> 31
        | _ -> 0
      in
      y >= 1 && d >= 1 && d <= days

exception Bad_request of string

let bad message = raise (Bad_request message)

let json ?(status = `OK) value =
  Dream.json ~status (Yojson.Safe.to_string value)

let protect f request =
  try f request with
  | Bad_request message ->
      json ~status:`Bad_Request (`Assoc ["error", `String message])

let check_date date =
  if not (valid_date date) then bad "date deve essere una data valida YYYY-MM-DD";
  date

let query_parameters request allowed =
  let queries = Dream.all_queries request in
  let seen = Hashtbl.create 8 in
  List.iter (fun (key, _) ->
    if not (List.mem key allowed) then bad ("Parametro sconosciuto: " ^ key);
    if Hashtbl.mem seen key then bad ("Parametro ripetuto: " ^ key);
    Hashtbl.add seen key ()
  ) queries;
  queries

let unsigned name s =
  if not (digits s) then bad (name ^ " deve essere un intero decimale non negativo");
  (* Parsing decimale esplicito: niente prefissi, separatori o overflow. *)
  String.fold_left (fun acc c ->
    let digit = Char.code c - Char.code '0' in
    if acc > (max_int - digit) / 10 then bad (name ^ " troppo grande");
    acc * 10 + digit
  ) 0 s

let dish_json d =
  `Assoc [
    "id", `Int d.id;
    "date", `String d.date;
    "name", `String d.name;
    "category", `String d.category;
    "vegetarian", `Bool d.vegetarian;
    "price_cents", `Int d.price_cents;
  ]

let paginate offset limit items =
  let rec drop n xs =
    if n = 0 then xs else
      match xs with [] -> [] | _ :: tail -> drop (n - 1) tail
  in
  let rec take n acc xs =
    if n = 0 then List.rev acc else
      match xs with
      | [] -> List.rev acc
      | x :: tail -> take (n - 1) (x :: acc) tail
  in
  take limit [] (drop offset items)

let list_menus catalog request =
  let params = query_parameters request
      ["date"; "category"; "vegetarian"; "offset"; "limit"] in
  let get key = List.assoc_opt key params in
  let date = match get "date" with
    | None -> bad "Parametro date obbligatorio"
    | Some date -> check_date date
  in
  let category = match get "category" with
    | Some s when String.trim s = "" -> bad "category non deve essere vuota"
    | value -> value
  in
  let vegetarian = match get "vegetarian" with
    | None -> None
    | Some "true" -> Some true
    | Some "false" -> Some false
    | Some _ -> bad "vegetarian deve essere true o false"
  in
  let offset = match get "offset" with
    | None -> 0 | Some s -> unsigned "offset" s
  in
  let limit = match get "limit" with
    | None -> 20 | Some s -> unsigned "limit" s
  in
  if limit < 1 || limit > 100 then bad "limit deve essere compreso tra 1 e 100";
  let filtered = List.filter (fun d ->
    d.date = date &&
    (match category with None -> true | Some c -> d.category = c) &&
    (match vegetarian with None -> true | Some v -> d.vegetarian = v)
  ) catalog in
  let sorted = List.sort (fun a b ->
    let by_price = Int.compare a.price_cents b.price_cents in
    if by_price = 0 then Int.compare a.id b.id else by_price
  ) filtered in
  json (`Assoc [
    "items", `List (List.map dish_json (paginate offset limit sorted));
    "total", `Int (List.length filtered);
  ])

module Categories = Map.Make (String)

(* Calcola floor(sum / count) senza far traboccare la somma dei prezzi.
   I resti vengono normalizzati a ogni passo; due resti OCaml int
   entrano sempre in un Int64, anche su piattaforme a 64 bit. *)
let average prices =
  let n = Int64.of_int (List.length prices) in
  let quotient, _ = List.fold_left (fun (q, r) price ->
    let p = Int64.of_int price in
    let remainders = Int64.add r (Int64.rem p n) in
    let q = Int64.add q
        (Int64.add (Int64.div p n) (Int64.div remainders n)) in
    q, Int64.rem remainders n
  ) (0L, 0L) prices in
  Int64.to_int quotient

let summary catalog request =
  let _ = query_parameters request [] in
  let date = check_date (Dream.param request "date") in
  let groups = List.fold_left (fun groups d ->
    if d.date <> date then groups else
      Categories.update d.category (function
        | None -> Some [d.price_cents]
        | Some prices -> Some (d.price_cents :: prices)
      ) groups
  ) Categories.empty catalog in
  let categories = Categories.bindings groups |> List.map (fun (category, prices) ->
    `Assoc [
      "category", `String category;
      "count", `Int (List.length prices);
      "average_price_cents", `Int (average prices);
    ]
  ) in
  json (`Assoc ["date", `String date; "categories", `List categories])

let validate_catalog catalog =
  let ids = Hashtbl.create 32 in
  List.iter (fun d ->
    if Hashtbl.mem ids d.id then invalid_arg "Menu_api: id duplicato";
    if not (valid_date d.date) then invalid_arg "Menu_api: data non valida";
    if String.trim d.category = "" then invalid_arg "Menu_api: categoria vuota";
    if d.price_cents < 0 then invalid_arg "Menu_api: prezzo negativo";
    Hashtbl.add ids d.id ()
  ) catalog

let routes catalog =
  validate_catalog catalog;
  [
    Dream.get "/menus" (protect (list_menus catalog));
    Dream.get "/menus/:date/summary" (protect (summary catalog));
  ]
