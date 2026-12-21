open Js_of_ocaml

module Js = Js_of_ocaml.Js
module Dom_html = Js_of_ocaml.Dom_html

(* Il limite mantiene esatti tutti i calcoli sui numeri JavaScript. *)
let max_cents = 9_000_000_000_000_000

type roommate = { id : int; name : string }
type expense = {
  description : string;
  amount : int;
  payer : int;
  participants : int list;
}

let document = Dom_html.document
let str = Js.string
let text s = document##createTextNode (str s)
let append parent child = Dom.appendChild parent child
let element tag = document##createElement (str tag)
let set_text node value = node##.textContent := Js.some (str value)
let input kind =
  let x = Dom_html.createInput document in
  x##.type_ := str kind;
  x
let button label =
  let b = Dom_html.createButton document in
  b##.type_ := str "button";
  set_text b label;
  b
let on_click node f =
  node##.onclick := Dom_html.handler (fun _ -> f (); Js._false)
let on_submit node f =
  node##.onsubmit := Dom_html.handler (fun _ -> f (); Js._false)
let euro cents =
  let sign = if cents < 0 then "-" else "" in
  let n = abs cents in
  Printf.sprintf "%s%d,%02d €" sign (n / 100) (n mod 100)
let parse_positive_int s =
  let s = String.trim s in
  if s = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') s)
  then None
  else match int_of_string_opt s with
    | Some n when n > 0 && n <= max_cents -> Some n
    | _ -> None

let mount root =
  let roommates = ref [] in
  let expenses = ref [] in
  let next_id = ref 0 in
  let clear node = set_text node "" in
  clear root;
  let title = element "h1" in
  set_text title "Spese dell'appartamento";
  append root title;
  let message = element "p" in
  message##setAttribute (str "role") (str "alert");
  append root message;
  let report s = set_text message s in
  let heading s = let h = element "h2" in set_text h s; append root h in
  heading "Coinquilini";
  let people_list = element "ul" in
  append root people_list;
  let people_form = Dom_html.createForm document in
  let name_input = input "text" in
  name_input##.placeholder := str "Nome del coinquilino";
  name_input##.required := Js._true;
  let add_person = Dom_html.createButton document in
  add_person##.type_ := str "submit";
  set_text add_person "Aggiungi coinquilino";
  append people_form name_input;
  append people_form add_person;
  append root people_form;
  heading "Nuova spesa";
  let expense_form = Dom_html.createForm document in
  let description = input "text" in
  description##.placeholder := str "Descrizione";
  description##.required := Js._true;
  let amount = input "number" in
  amount##.placeholder := str "Importo in centesimi";
  amount##.min := str "1";
  amount##.step := str "1";
  amount##.required := Js._true;
  let payer = Dom_html.createSelect document in
  let participant_box = element "fieldset" in
  let submit_expense = Dom_html.createButton document in
  submit_expense##.type_ := str "submit";
  set_text submit_expense "Registra spesa";
  let labelled label child =
    let container = element "label" in
    append container (text (label ^ " "));
    append container child;
    append expense_form container;
    append expense_form (element "br")
  in
  labelled "Descrizione" description;
  labelled "Centesimi" amount;
  labelled "Pagante" payer;
  append expense_form participant_box;
  append expense_form submit_expense;
  append root expense_form;
  heading "Spese";
  let expense_list = element "ul" in
  append root expense_list;
  let total_node = element "p" in
  append root total_node;
  heading "Saldi";
  let balances = element "ul" in
  append root balances;
  let checks = ref [] in
  let name id =
    match List.find_opt (fun p -> p.id = id) !roommates with
    | Some p -> p.name
    | None -> "?"
  in
  let total () = List.fold_left (fun sum e -> sum + e.amount) 0 !expenses in
  let rec render () =
    clear people_list;
    List.iter (fun p ->
      let li = element "li" in
      append li (text (p.name ^ " "));
      let remove = button "Rimuovi" in
      on_click remove (fun () ->
        if List.exists (fun e -> e.payer = p.id || List.mem p.id e.participants) !expenses
        then report "Impossibile rimuovere un coinquilino presente in una spesa."
        else (roommates := List.filter (fun q -> q.id <> p.id) !roommates; report ""; render ()));
      append li remove;
      append people_list li) !roommates;
    clear payer;
    clear participant_box;
    let legend = element "legend" in
    set_text legend "Partecipanti (ripartizione nell'ordine di inserimento dei coinquilini)";
    append participant_box legend;
    checks := List.map (fun p ->
      let option = Dom_html.createOption document in
      option##.value := str (string_of_int p.id);
      set_text option p.name;
      append payer option;
      let checkbox = input "checkbox" in
      let label = element "label" in
      append label checkbox;
      append label (text p.name);
      append participant_box label;
      append participant_box (element "br");
      (p.id, checkbox)) !roommates;
    clear expense_list;
    List.iteri (fun index e ->
      let li = element "li" in
      let participants = String.concat ", " (List.map name e.participants) in
      append li (text (Printf.sprintf "%s — %s; pagato da %s; partecipanti: %s "
        e.description (euro e.amount) (name e.payer) participants));
      let remove = button "Elimina" in
      on_click remove (fun () ->
        expenses := List.filteri (fun i _ -> i <> index) !expenses;
        report ""; render ());
      append li remove;
      append expense_list li) !expenses;
    set_text total_node ("Totale spese: " ^ euro (total ()));
    clear balances;
    List.iter (fun p ->
      let paid, owed = List.fold_left (fun (paid, owed) e ->
        let paid = if e.payer = p.id then paid + e.amount else paid in
        let count = List.length e.participants in
        let base = e.amount / count and remainder = e.amount mod count in
        let rec share i = function
          | [] -> 0
          | id :: rest -> if id = p.id then base + (if i < remainder then 1 else 0)
                          else share (i + 1) rest
        in
        (paid, owed + share 0 e.participants)) (0, 0) !expenses in
      let li = element "li" in
      set_text li (Printf.sprintf "%s: pagato %s; quota %s; saldo %s"
        p.name (euro paid) (euro owed) (euro (paid - owed)));
      append balances li) !roommates
  in
  on_submit people_form (fun () ->
    let name = String.trim (Js.to_string name_input##.value) in
    if name = "" then report "Inserisci un nome."
    else if List.exists (fun p -> p.name = name) !roommates then report "Nome già presente."
    else (
      let id = !next_id in
      incr next_id;
      roommates := !roommates @ [{ id; name }];
      name_input##.value := str "";
      report ""; render ()));
  on_submit expense_form (fun () ->
    let desc = String.trim (Js.to_string description##.value) in
    let selected = List.filter_map (fun (id, box) -> if Js.to_bool box##.checked then Some id else None) !checks in
    let payer_id = int_of_string_opt (Js.to_string payer##.value) in
    match desc, parse_positive_int (Js.to_string amount##.value), payer_id, selected with
    | "", _, _, _ -> report "Inserisci una descrizione."
    | _, None, _, _ -> report "Inserisci un importo intero positivo valido in centesimi."
    | _, _, None, _ -> report "Aggiungi e seleziona un pagante."
    | _, _, _, [] -> report "Seleziona almeno un partecipante."
    | _, Some value, Some payer_id, _ ->
      if not (List.exists (fun p -> p.id = payer_id) !roommates) then report "Pagante non valido."
      else if value > max_cents - total () then report "Il totale supera il limite consentito."
      else (
        expenses := !expenses @ [{ description = desc; amount = value; payer = payer_id; participants = selected }];
        description##.value := str "";
        amount##.value := str "";
        report ""; render ()));
  render ()
