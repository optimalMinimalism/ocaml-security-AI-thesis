open Js_of_ocaml

let config : Gift_box.config = {
  products = [
    { id = "tea"; name = "Tè"; price_cents = 800; size = 2 };
    { id = "honey"; name = "Miele"; price_cents = 1200; size = 3 };
    { id = "chocolate"; name = "Cioccolato"; price_cents = 650; size = 1 };
    { id = "cup"; name = "Tazza"; price_cents = 1500; size = 4 };
  ];
  boxes = [
    { id = "small"; name = "Scatola piccola"; capacity = 6; price_cents = 300 };
    { id = "large"; name = "Scatola grande"; capacity = 12; price_cents = 500 };
  ];
  packing_cents = 250;
  discount_threshold_cents = 2000;
  discount_percent = 10;
}

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
  | None -> failwith "Elemento app non trovato"
  | Some root -> Gift_box.mount root config
