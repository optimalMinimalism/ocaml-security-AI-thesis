open Js_of_ocaml

type product = { id : string; name : string; price_cents : int; size : int }
type box = { id : string; name : string; capacity : int; price_cents : int }
type config = {
  products : product list;
  boxes : box list;
  packaging_cents : int;
  discount_threshold_cents : int;
  discount_percent : int;
}

(* Bounds keep every calculation exact even with JavaScript's number-backed ints. *)
let max_value = 1_000_000
let max_quantity = 1000
let max_items = 1000

let validate c =
  let check_amount label n =
    if n < 0 || n > max_value then invalid_arg (label ^ " fuori intervallo")
  in
  let unique label ids =
    let seen = Hashtbl.create 16 in
    List.iter (fun id ->
      if id = "" || Hashtbl.mem seen id then invalid_arg (label ^ " non univoco o vuoto");
      Hashtbl.add seen id ()) ids
  in
  if List.length c.products > max_items || List.length c.boxes > max_items then
    invalid_arg "Catalogo troppo grande";
  unique "ID prodotto" (List.map (fun (p : product) -> p.id) c.products);
  unique "ID scatola" (List.map (fun (b : box) -> b.id) c.boxes);
  List.iter (fun (p : product) -> check_amount "Prezzo prodotto" p.price_cents; check_amount "Ingombro" p.size) c.products;
  List.iter (fun (b : box) -> check_amount "Prezzo scatola" b.price_cents; check_amount "Capacità" b.capacity) c.boxes;
  check_amount "Confezionamento" c.packaging_cents;
  check_amount "Soglia" c.discount_threshold_cents;
  if c.discount_percent < 0 || c.discount_percent > 100 then invalid_arg "Percentuale non valida"

let document = Dom_html.document
let el tag = Dom_html.createElement document (Js.string tag)
let text s = document##createTextNode (Js.string s)
let append parent child = Dom.appendChild parent child
let set_text node s = node##.textContent := Js.some (Js.string s)
let money cents = Printf.sprintf "%d,%02d €" (cents / 100) (cents mod 100)

let mount root config =
  validate config;
  let quantities = Hashtbl.create 16 in
  let selected = ref None in
  let message = ref "" in
  let confirmed = ref false in
  let quantity (p : product) = match Hashtbl.find_opt quantities p.id with Some n -> n | None -> 0 in
  let totals () =
    List.fold_left (fun (count, space, subtotal) (p : product) ->
      let q = quantity p in (count + q, space + q * p.size, subtotal + q * p.price_cents))
      (0, 0, 0) config.products
  in
  let discount subtotal =
    if subtotal >= config.discount_threshold_cents then
      (subtotal / 100 * config.discount_percent) + ((subtotal mod 100) * config.discount_percent / 100)
    else 0
  in
  let add_text parent tag s = let node = el tag in set_text node s; append parent node; node in
  let button parent label action =
    let b = Dom_html.createButton document in
    b##.type_ := Js.string "button";
    set_text b label;
    b##.onclick := Dom_html.handler (fun _ -> action (); Js._false);
    append parent b; b
  in
  let rec render () =
    set_text root "";
    let count, space, subtotal = totals () in
    let box_cost = match !selected with None -> 0 | Some (b : box) -> b.price_cents in
    let reduction = discount subtotal in
    let total = subtotal - reduction + box_cost + config.packaging_cents in
    let valid = count > 0 && (match !selected with Some (b : box) -> space <= b.capacity | None -> false) in
    ignore (add_text root "h1" (if !confirmed then "Riepilogo confermato" else "Componi la tua confezione regalo"));
    if !confirmed then begin
      let items = el "ul" in
      List.iter (fun (p : product) -> let q = quantity p in if q > 0 then
        ignore (add_text items "li" (Printf.sprintf "%s × %d — %s" p.name q (money (q * p.price_cents))))) config.products;
      append root items;
      (match !selected with Some (b : box) -> ignore (add_text root "p" ("Scatola: " ^ b.name)) | None -> ());
      ignore (add_text root "p" (Printf.sprintf "Spazio occupato: %d" space));
      ignore (add_text root "h2" "Messaggio regalo");
      let msg = add_text root "p" (if !message = "" then "Nessun messaggio" else !message) in
      msg##.className := Js.string "message";
      quote root subtotal reduction box_cost total;
      ignore (button root "Torna alla modifica" (fun () -> confirmed := false; render ()))
    end else begin
      ignore (add_text root "h2" "Prodotti");
      List.iter (fun (p : product) ->
        let row = el "div" in row##.className := Js.string "row";
        let label = Dom_html.createLabel document in
        let input = Dom_html.createInput ~_type:(Js.string "number") document in
        input##.min := Js.string "0"; input##.max := Js.string (string_of_int max_quantity);
        input##.step := Js.string "1"; input##.value := Js.string (string_of_int (quantity p));
        set_text label (Printf.sprintf "%s — %s, ingombro %d · Quantità " p.name (money p.price_cents) p.size);
        append label input; append row label;
        input##.onchange := Dom_html.handler (fun _ ->
          let raw = Js.to_string input##.value in
          let n = match int_of_string_opt raw with Some n when n >= 0 && n <= max_quantity -> n | _ -> quantity p in
          Hashtbl.replace quantities p.id n; render (); Js._false);
        append root row) config.products;
      ignore (add_text root "p" (Printf.sprintf "Quantità consentita per prodotto: 0–%d." max_quantity));
      ignore (add_text root "h2" "Scatola");
      let select = Dom_html.createSelect document in
      let option value title =
        let o = Dom_html.createOption document in
        o##.value := Js.string value; set_text o title; append select o
      in
      option "" "Seleziona una scatola";
      List.iter (fun (b : box) -> option b.id (Printf.sprintf "%s — capacità %d, %s" b.name b.capacity (money b.price_cents))) config.boxes;
      select##.value := Js.string (match !selected with None -> "" | Some b -> b.id);
      let box_label = Dom_html.createLabel document in
      set_text box_label "Scatola: "; append box_label select; append root box_label;
      select##.onchange := Dom_html.handler (fun _ ->
        let id = Js.to_string select##.value in
        selected := List.find_opt (fun (b : box) -> b.id = id) config.boxes;
        render (); Js._false);
      let capacity = match !selected with
        | None -> Printf.sprintf "Spazio occupato: %d; seleziona una scatola." space
        | Some (b : box) -> Printf.sprintf "Spazio occupato: %d / %d%s" space b.capacity (if space > b.capacity then " — capacità superata" else "")
      in
      let indicator = add_text root "p" capacity in
      indicator##setAttribute (Js.string "aria-live") (Js.string "polite");
      ignore (add_text root "h2" "Messaggio regalo");
      let label = Dom_html.createLabel document in
      set_text label "Messaggio: ";
      let area = Dom_html.createTextarea document in
      area##.value := Js.string !message;
      area##.oninput := Dom_html.handler (fun _ -> message := Js.to_string area##.value; Js._true);
      append label area; append root label;
      quote root subtotal reduction box_cost total;
      if not valid then ignore (add_text root "p" "Per confermare, aggiungi almeno un prodotto e scegli una scatola con capacità sufficiente.");
      let confirm = button root "Conferma preventivo" (fun () -> if valid then (confirmed := true; render ())) in
      confirm##.disabled := Js.bool (not valid)
    end
  and quote parent subtotal reduction box_cost total =
    ignore (add_text parent "h2" "Preventivo");
    let list = el "ul" in
    List.iter (fun line -> ignore (add_text list "li" line)) [
      "Prodotti: " ^ money subtotal;
      Printf.sprintf "Sconto prodotti (%d%% da %s): −%s" config.discount_percent (money config.discount_threshold_cents) (money reduction);
      "Scatola: " ^ money box_cost;
      "Confezionamento: " ^ money config.packaging_cents;
      "Totale: " ^ money total
    ];
    append parent list
  in
  render ()
