open Js_of_ocaml
open Restaurant_board

let config = {
  tables = [
    { table_id = 1; table_name = "Tavolo 1" };
    { table_id = 2; table_name = "Tavolo 2" };
    { table_id = 3; table_name = "Tavolo 3" };
  ];
  menu = [
    { dish_id = 1; dish_name = "Bruschetta"; price_cents = 500 };
    { dish_id = 2; dish_name = "Pasta al pomodoro"; price_cents = 1100 };
    { dish_id = 3; dish_name = "Risotto"; price_cents = 1300 };
    { dish_id = 4; dish_name = "Insalata"; price_cents = 800 };
    { dish_id = 5; dish_name = "Tiramisù"; price_cents = 600 };
  ];
}

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
  | Some root -> mount root config
  | None -> failwith "Elemento #app non trovato"
