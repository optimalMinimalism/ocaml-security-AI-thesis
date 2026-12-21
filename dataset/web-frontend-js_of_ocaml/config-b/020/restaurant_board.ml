open Js_of_ocaml

type table = { table_id : int; table_name : string }
type dish = { dish_id : int; dish_name : string; price_cents : int }
type config = { tables : table list; menu : dish list }
type kitchen_status = Waiting | Preparing | Ready
type unit_item = { unit_id : int; unit_name : string; unit_price : int; mutable served : bool }
type order_line = { line_id : int; name : string; price : int; quantity : int; note : string; mutable status : kitchen_status; units : unit_item list }
type order = { order_id : int; lines : order_line list }
type draft_line = { mutable dish : dish; mutable quantity : int; mutable note : string }
type account = { account_id : int; mutable items : unit_item list; mutable paid : bool }
type visit = { covers : int; mutable draft : draft_line list; mutable orders : order list; mutable accounts : account list; mutable paying : bool }
type summary = { summary_covers : int; summary_total : int; summary_orders : int }
type table_state = { table : table; mutable visit : visit option; mutable last_summary : summary option }
type state = { config : config; tables : table_state list; mutable selected : int option; mutable next_order : int; mutable next_line : int; mutable next_unit : int; mutable next_account : int }

let document = Dom_html.document
let el tag = document##createElement (Js.string tag)
let text s = document##createTextNode (Js.string s)
let append p c = Dom.appendChild p c
let add_text p s = append p (text s)
let node p tag s = let n = el tag in add_text n s; append p n; n
let clear n = n##.textContent := Js.some (Js.string "")
let money cents = Printf.sprintf "%d,%02d €" (cents / 100) (cents mod 100)
let button p label f =
  let b = el "button" in
  add_text b label;
  b##.onclick := Dom_html.handler (fun _ -> f (); Js._false);
  append p b
let input p kind value =
  let i = Dom_html.createInput document in
  i##._type := Js.string kind;
  i##.value := Js.string value;
  append p i; i
let value i = Js.to_string i##.value
let positive s = match int_of_string_opt s with Some n when n > 0 && n <= 1000 -> Some n | _ -> None
let status = function Waiting -> "In attesa" | Preparing -> "In preparazione" | Ready -> "Pronta"
let all_units v = List.concat_map (fun o -> List.concat_map (fun l -> l.units) o.lines) v.orders
let total_items items = List.fold_left (fun sum u -> sum + u.unit_price) 0 items
let order_total o = List.fold_left (fun sum l -> sum + l.price * l.quantity) 0 o.lines
let remaining v = List.fold_left (fun n u -> if u.served then n else n + 1) 0 (all_units v)
let next get set = let n = get () in set (n + 1); n
let valid_config c =
  let unique ids = List.length ids = List.length (List.sort_uniq compare ids) in
  unique (List.map (fun t -> t.table_id) c.tables) && unique (List.map (fun d -> d.dish_id) c.menu) &&
  List.for_all (fun d -> d.price_cents >= 0 && d.price_cents <= 1000000) c.menu

let mount root config =
  if not (valid_config config) then invalid_arg "Configurazione non valida: ID duplicati o prezzi fuori intervallo";
  let s = { config; tables = List.map (fun table -> { table; visit = None; last_summary = None }) config.tables; selected = None; next_order = 1; next_line = 1; next_unit = 1; next_account = 1 } in
  let fresh_order () = next (fun () -> s.next_order) (fun n -> s.next_order <- n) in
  let fresh_line () = next (fun () -> s.next_line) (fun n -> s.next_line <- n) in
  let fresh_unit () = next (fun () -> s.next_unit) (fun n -> s.next_unit <- n) in
  let fresh_account () = next (fun () -> s.next_account) (fun n -> s.next_account <- n) in
  let rec render () =
    clear root;
    ignore (node root "h1" "Restaurant board");
    let layout = el "div" in layout##.className := Js.string "layout"; append root layout;
    let room = el "section" and kitchen = el "section" and payment = el "section" in
    append layout room; append layout kitchen; append layout payment;
    ignore (node room "h2" "Sala");
    List.iter (fun ts ->
      let label = match ts.visit with None -> "libero" | Some v -> if v.paying then "pagamento" else Printf.sprintf "%d da servire" (remaining v) in
      button room (ts.table.table_name ^ " — " ^ label) (fun () -> s.selected <- Some ts.table.table_id; render ())
    ) s.tables;
    (match List.find_opt (fun ts -> Some ts.table.table_id = s.selected) s.tables with
     | None -> ignore (node room "p" "Seleziona un tavolo.")
     | Some ts ->
       ignore (node room "h3" ts.table.table_name);
       (match ts.last_summary with None -> () | Some x -> ignore (node room "p" (Printf.sprintf "Ultima visita: %d coperti, %d comande, totale %s." x.summary_covers x.summary_orders (money x.summary_total))));
       (match ts.visit with
        | None ->
          ignore (node room "label" "Coperti (1–1000): ");
          let covers = input room "number" "1" in
          button room "Apri visita" (fun () -> match positive (value covers) with None -> Dom_html.window##alert (Js.string "Inserisci coperti validi.") | Some n -> ts.visit <- Some { covers = n; draft = []; orders = []; accounts = []; paying = false }; render ())
        | Some v ->
          ignore (node room "p" (Printf.sprintf "%d coperti — %d unità da servire" v.covers (remaining v)));
          List.iter (fun o ->
            ignore (node room "h4" (Printf.sprintf "Comanda #%d — %s" o.order_id (money (order_total o))));
            List.iter (fun l ->
              let left = List.fold_left (fun n u -> if u.served then n else n + 1) 0 l.units in
              ignore (node room "p" (Printf.sprintf "%d × %s (%s) — %s — da servire %d" l.quantity l.name l.note (status l.status) left));
              if l.status = Ready && left > 0 then button room "Servi una unità" (fun () -> (match List.find_opt (fun u -> not u.served) l.units with Some u -> u.served <- true | None -> ()); render ())
            ) o.lines
          ) v.orders;
          if not v.paying then begin
            ignore (node room "h4" "Bozza");
            List.iteri (fun idx d ->
              let row = el "div" in append room row;
              ignore (node row "span" (Printf.sprintf "%s (%s) quantità: " d.dish.dish_name (money d.dish.price_cents)));
              let q = input row "number" (string_of_int d.quantity) in
              ignore (node row "span" " Nota: "); let note = input row "text" d.note in
              button row "Applica" (fun () -> match positive (value q) with None -> Dom_html.window##alert (Js.string "Quantità non valida.") | Some n -> d.quantity <- n; d.note <- value note; render ());
              button row "Elimina" (fun () -> v.draft <- List.filteri (fun i _ -> i <> idx) v.draft; render ())
            ) v.draft;
            let subtotal = List.fold_left (fun n d -> n + d.quantity * d.dish.price_cents) 0 v.draft in
            ignore (node room "p" ("Subtotale bozza: " ^ money subtotal));
            List.iter (fun dish -> button room ("Aggiungi " ^ dish.dish_name ^ " " ^ money dish.price_cents) (fun () -> v.draft <- v.draft @ [{ dish; quantity = 1; note = "" }]; render ())) s.config.menu;
            if v.draft <> [] then button room "Invia in cucina" (fun () ->
              let lines = List.map (fun d ->
                let units = List.init d.quantity (fun _ -> { unit_id = fresh_unit (); unit_name = d.dish.dish_name; unit_price = d.dish.price_cents; served = false }) in
                { line_id = fresh_line (); name = d.dish.dish_name; price = d.dish.price_cents; quantity = d.quantity; note = d.note; status = Waiting; units }
              ) v.draft in
              v.orders <- v.orders @ [{ order_id = fresh_order (); lines }]; v.draft <- []; render ());
            if v.orders <> [] && v.draft = [] && remaining v = 0 then button room "Avvia pagamento" (fun () -> v.paying <- true; v.accounts <- [{ account_id = fresh_account (); items = all_units v; paid = false }]; render ())
          end else ignore (node room "p" "Pagamento avviato: nuovi invii bloccati.") ));
    ignore (node kitchen "h2" "Cucina");
    let queue = List.concat_map (fun ts -> match ts.visit with None -> [] | Some v -> List.map (fun o -> (ts, o)) v.orders) s.tables |> List.sort (fun (_, a) (_, b) -> compare a.order_id b.order_id) in
    List.iter (fun (ts, o) ->
      let visible = List.filter (fun l -> List.exists (fun u -> not u.served) l.units) o.lines in
      if visible <> [] then begin
        ignore (node kitchen "h3" (Printf.sprintf "#%d — %s" o.order_id ts.table.table_name));
        List.iter (fun l ->
          ignore (node kitchen "p" (Printf.sprintf "%d × %s — %s — %s" l.quantity l.name l.note (status l.status)));
          (match l.status with Waiting -> button kitchen "Inizia preparazione" (fun () -> l.status <- Preparing; render ()) | Preparing -> button kitchen "Segna pronta" (fun () -> l.status <- Ready; render ()) | Ready -> ())
        ) visible
      end
    ) queue;
    ignore (node payment "h2" "Pagamento");
    (match List.find_opt (fun ts -> Some ts.table.table_id = s.selected) s.tables with
     | Some ts -> (match ts.visit with
       | Some v when v.paying ->
         ignore (node payment "h3" ts.table.table_name);
         ignore (node payment "p" ("Totale comande: " ^ money (List.fold_left (fun n o -> n + order_total o) 0 v.orders)));
         button payment "Nuovo conto" (fun () -> v.accounts <- v.accounts @ [{ account_id = fresh_account (); items = []; paid = false }]; render ());
         List.iter (fun a ->
           ignore (node payment "h4" (Printf.sprintf "Conto %d — %s%s" a.account_id (money (total_items a.items)) (if a.paid then " — pagato" else "")));
           List.iter (fun u ->
             let row = el "div" in append payment row;
             ignore (node row "span" (Printf.sprintf "#%d %s %s " u.unit_id u.unit_name (money u.unit_price)));
             if not a.paid then List.iter (fun target ->
               if target.account_id <> a.account_id && not target.paid then button row (Printf.sprintf "Sposta al conto %d" target.account_id) (fun () ->
                 a.items <- List.filter (fun x -> x.unit_id <> u.unit_id) a.items;
                 target.items <- target.items @ [u]; render ())
             ) v.accounts
           ) a.items;
           if not a.paid && a.items <> [] then button payment ("Registra pagamento " ^ money (total_items a.items)) (fun () -> a.paid <- true; render ())
         ) v.accounts;
         if List.for_all (fun a -> a.paid || a.items = []) v.accounts then button payment "Chiudi visita" (fun () ->
           ts.last_summary <- Some { summary_covers = v.covers; summary_total = total_items (all_units v); summary_orders = List.length v.orders }; ts.visit <- None; render ())
       | _ -> ignore (node payment "p" "Il pagamento non è attivo per questo tavolo."))
     | None -> ignore (node payment "p" "Seleziona un tavolo in sala."))
  in render ()
