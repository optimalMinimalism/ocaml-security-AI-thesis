open Js_of_ocaml

let config : Gift_box.config = {
  products = [
    { id = "tea"; name = "Tè"; price_cents = 600; size = 2 };
    { id = "jam"; name = "Confettura"; price_cents = 850; size = 3 };
    { id = "chocolate"; name = "Cioccolato"; price_cents = 500; size = 1 };
    { id = "mug"; name = "Tazza"; price_cents = 1200; size = 4 };
  ];
  boxes = [
    { id = "small"; name = "Scatola piccola"; capacity = 6; price_cents = 300 };
    { id = "large"; name = "Scatola grande"; capacity = 12; price_cents = 500 };
  ];
  packaging_cents = 200;
  discount_threshold_cents = 2000;
  discount_percent = 10;
}

let () =
  match Dom_html.getElementById_opt "app" with
  | None -> failwith "Elemento #app non trovato"
  | Some root -> Gift_box.mount root config
