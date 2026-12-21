open Js_of_ocaml

type product = {
  id : string;
  name : string;
  price_cents : int;
  size : int;
}

type box = {
  id : string;
  name : string;
  capacity : int;
  price_cents : int;
}

type config = {
  products : product list;
  boxes : box list;
  packing_cents : int;
  discount_threshold_cents : int;
  discount_percent : int;
}

let document = Dom_html.document
let text s = document##createTextNode (Js.string s)
let append parent child = Dom.appendChild parent child
let money n = Printf.sprintf "%d,%02d €" (n / 100) (n mod 100)

let element tag = document##createElement (Js.string tag)
let add_text parent s = append parent (text s)
let line parent tag s =
  let node = element tag in
  add_text node s;
  append parent node;
  node

let button label action =
  let b = Dom_html.createButton document in
  b##.type_ := Js.string "button";
  add_text b label;
  b##.onclick := Dom_html.handler (fun _ -> action (); Js._false);
  b

let mount root config =
  let quantities = Hashtbl.create 16 in
  let selected = ref None in
  let message = ref "" in
  let confirmed = ref false in
  let quantity (p : product) = Option.value (Hashtbl.find_opt quantities p.id) ~default:0 in
  let totals () =
    List.fold_left (fun (count, space, subtotal) (p : product) ->
      let q = quantity p in
      (count + q, space + q * p.size, subtotal + q * p.price_cents)
    ) (0, 0, 0) config.products
  in
  let discount subtotal =
    if subtotal >= config.discount_threshold_cents then
      (subtotal / 100 * config.discount_percent) +
      (subtotal mod 100 * config.discount_percent / 100)
    else 0
  in
  let rec render () =
    root##.innerHTML := Js.string "";
    let count, space, subtotal = totals () in
    let reduction = discount subtotal in
    let box_price = match !selected with None -> 0 | Some (b : box) -> b.price_cents in
    let total = subtotal - reduction + box_price + config.packing_cents in
    let heading = if !confirmed then "Riepilogo confermato" else "Componi la tua confezione regalo" in
    ignore (line root "h1" heading);
    if !confirmed then begin
      let ul = element "ul" in
      List.iter (fun (p : product) ->
        let q = quantity p in
        if q > 0 then ignore (line ul "li" (Printf.sprintf "%s × %d — %s" p.name q (money (p.price_cents * q))))
      ) config.products;
      append root ul;
      (match !selected with
       | None -> ()
       | Some b -> ignore (line root "p" ("Scatola: " ^ b.name)));
      ignore (line root "p" ("Messaggio regalo: " ^ (if !message = "" then "—" else !message)));
      ignore (line root "p" (Printf.sprintf "Spazio occupato: %d" space));
      price_details root subtotal reduction box_price total;
      append root (button "Torna alla modifica" (fun () -> confirmed := false; render ()))
    end else begin
      ignore (line root "h2" "Prodotti");
      List.iter (fun (p : product) ->
        let row = element "div" in
        row##.className := Js.string "product";
        ignore (line row "span" (Printf.sprintf "%s — %s, ingombro %d" p.name (money p.price_cents) p.size));
        let controls = element "span" in
        append controls (button "−" (fun () ->
          Hashtbl.replace quantities p.id (max 0 (quantity p - 1)); render ()));
        ignore (line controls "strong" (string_of_int (quantity p)));
        append controls (button "+" (fun () ->
          Hashtbl.replace quantities p.id (quantity p + 1); render ()));
        append row controls;
        append root row
      ) config.products;
      ignore (line root "h2" "Scatola");
      let select = Dom_html.createSelect document in
      select##.id := Js.string "gift-box-select";
      let add_option value label =
        let option = Dom_html.createOption document in
        option##.value := Js.string value;
        add_text option label;
        append select option
      in
      add_option "" "Seleziona una scatola";
      List.iteri (fun i (b : box) ->
        add_option (string_of_int i) (Printf.sprintf "%s — capacità %d, %s" b.name b.capacity (money b.price_cents))
      ) config.boxes;
      (match !selected with
       | None -> select##.value := Js.string ""
       | Some b ->
           List.iteri (fun i (candidate : box) ->
             if candidate.id = b.id then select##.value := Js.string (string_of_int i)
           ) config.boxes);
      select##.onchange := Dom_html.handler (fun _ ->
        let value = Js.to_string select##.value in
        selected := (match int_of_string_opt value with
          | None -> None
          | Some i -> List.nth_opt config.boxes i);
        render (); Js._false);
      append root select;
      let capacity_text, fits = match !selected with
        | None -> (Printf.sprintf "Spazio occupato: %d. Seleziona una scatola." space, false)
        | Some b ->
            (Printf.sprintf "Spazio occupato: %d / %d%s" space b.capacity
              (if space > b.capacity then " — capacità superata" else ""), space <= b.capacity)
      in
      ignore (line root "p" capacity_text);
      ignore (line root "h2" "Messaggio regalo");
      let textarea = Dom_html.createTextarea document in
      textarea##.value := Js.string !message;
      textarea##.oninput := Dom_html.handler (fun _ ->
        message := Js.to_string textarea##.value; Js._true);
      append root textarea;
      ignore (line root "h2" "Preventivo");
      price_details root subtotal reduction box_price total;
      let confirm = button "Conferma preventivo" (fun () -> confirmed := true; render ()) in
      confirm##.disabled := Js.bool (count = 0 || not fits);
      append root confirm;
      if count = 0 then ignore (line root "p" "Aggiungi almeno un prodotto per confermare.")
    end
  and price_details parent subtotal reduction box_price total =
    let dl = element "dl" in
    let entry label value =
      ignore (line dl "dt" label);
      ignore (line dl "dd" (money value))
    in
    entry "Prodotti" subtotal;
    entry "Sconto prodotti" reduction;
    entry "Scatola" box_price;
    entry "Confezionamento" config.packing_cents;
    entry "Totale" total;
    append parent dl
  in
  render ()
