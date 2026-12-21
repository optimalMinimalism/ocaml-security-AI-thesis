open Js_of_ocaml

type table = { id : int; name : string }
type dish = { id : int; name : string; price : int }
type config = { tables : table list; menu : dish list }
type stage = Waiting | Preparing | Ready
type unit_item = { uid : int; dish_name : string; price : int; mutable served : bool }
type order_line = { label : string; note : string; mutable stage : stage; units : unit_item list }
type order = { number : int; lines : order_line list }
type draft_line = { dish : dish; mutable quantity : int; mutable note : string }
type bill = { bid : int; mutable units : unit_item list; mutable paid : bool }
type visit = { table : table; covers : int; mutable draft : draft_line list; mutable orders : order list; mutable bills : bill list option }

type state = { config : config; mutable visits : visit list; mutable selected : int option; mutable next_order : int; mutable next_unit : int; mutable next_bill : int; mutable summaries : (int * string) list }

let document = Dom_html.document
let el tag = document##createElement (Js.string tag)
let text s = document##createTextNode (Js.string s)
let append parent child = Dom.appendChild parent child
let add_text parent s = append parent (text s)
let clear e = e##.innerHTML := Js.string ""
let money n = Printf.sprintf "%d,%02d €" (n / 100) (n mod 100)
let total units = List.fold_left (fun n u -> n + u.price) 0 units
let all_units v = List.concat_map (fun o -> List.concat_map (fun l -> l.units) o.lines) v.orders
let section parent title = let e = el "section" in let h = el "h3" in add_text h title; append e h; append parent e; e
let p parent s = let e = el "p" in add_text e s; append parent e
let button parent label f = let b = Dom_html.createButton document in b##.textContent := Js.some (Js.string label); b##.onclick := Dom_html.handler (fun _ -> f (); Js._false); append parent b
let input parent typ value = let i = Dom_html.createInput ~_type:(Js.string typ) document in i##.value := Js.string value; append parent i; i
let value i = Js.to_string i##.value
let positive s = match int_of_string_opt s with Some n when n > 0 -> Some n | _ -> None
let find_visit st id = List.find_opt (fun v -> v.table.id = id) st.visits
let stage_name = function Waiting -> "In attesa" | Preparing -> "In preparazione" | Ready -> "Pronta"

let mount root config =
  let st = { config; visits = []; selected = None; next_order = 1; next_unit = 1; next_bill = 1; summaries = [] } in
  let rec render () =
    clear root;
    let room = section root "Sala" in
    List.iter (fun (t : table) ->
      let label = match find_visit st t.id with None -> t.name ^ " — disponibile" | Some v -> let remaining = List.length (List.filter (fun u -> not u.served) (all_units v)) in Printf.sprintf "%s — occupato, %d da servire" t.name remaining in
      button room label (fun () -> st.selected <- Some t.id; render ())) config.tables;
    (match st.selected with
     | None -> p room "Seleziona un tavolo."
     | Some id ->
       (match List.find_opt (fun (t : table) -> t.id = id) config.tables with
        | None -> ()
        | Some t ->
          (match find_visit st id with
           | None ->
             p room ("Apri visita: " ^ t.name);
             (match List.assoc_opt id st.summaries with Some s -> p room s | None -> ());
             let covers = input room "number" "1" in covers##.min := Js.string "1";
             button room "Apri visita" (fun () -> match positive (value covers) with None -> Dom_html.window##alert (Js.string "Inserisci coperti positivi.") | Some n -> st.visits <- { table = t; covers = n; draft = []; orders = []; bills = None } :: st.visits; render ())
           | Some v ->
             p room (Printf.sprintf "%s — %d coperti" t.name v.covers);
             List.iter (fun o ->
               p room (Printf.sprintf "Comanda %d" o.number);
               List.iter (fun l ->
                 let served = List.length (List.filter (fun u -> u.served) l.units) in
                 p room (Printf.sprintf "%s × %d — %s — servite %d/%d — %s" l.label (List.length l.units) (stage_name l.stage) served (List.length l.units) l.note);
                 if l.stage = Ready && served < List.length l.units then button room "Servi una unità" (fun () -> match List.find_opt (fun u -> not u.served) l.units with Some u -> u.served <- true; render () | None -> ())) o.lines) v.orders;
             (match v.bills with
              | Some _ -> p room "Pagamento in corso: nuovi invii bloccati."
              | None ->
                let draft = section room "Bozza" in
                List.iter (fun d ->
                  let row = el "div" in append draft row;
                  add_text row (Printf.sprintf "%s (%s) " d.dish.name (money d.dish.price));
                  let q = input row "number" (string_of_int d.quantity) in q##.min := Js.string "1";
                  let note = input row "text" d.note in note##.placeholder := Js.string "Nota";
                  button row "Aggiorna" (fun () -> match positive (value q) with None -> Dom_html.window##alert (Js.string "Quantità non valida.") | Some n -> d.quantity <- n; d.note <- value note; render ());
                  button row "Elimina" (fun () -> v.draft <- List.filter (fun x -> x != d) v.draft; render ())) v.draft;
                p draft ("Subtotale: " ^ money (List.fold_left (fun n d -> n + d.quantity * d.dish.price) 0 v.draft));
                List.iter (fun (dish : dish) -> button draft ("Aggiungi " ^ dish.name ^ " " ^ money dish.price) (fun () -> v.draft <- v.draft @ [{ dish; quantity = 1; note = "" }]; render ())) config.menu;
                button draft "Invia in cucina" (fun () -> if v.draft <> [] then (let lines = List.map (fun d -> let units = List.init d.quantity (fun _ -> let uid = st.next_unit in st.next_unit <- uid + 1; { uid; dish_name = d.dish.name; price = d.dish.price; served = false }) in { label = d.dish.name; note = d.note; stage = Waiting; units }) v.draft in let number = st.next_order in st.next_order <- number + 1; v.orders <- v.orders @ [{ number; lines }]; v.draft <- []; render ())); 
                button room "Avvia conto" (fun () -> let units = all_units v in if units = [] || v.draft <> [] || List.exists (fun u -> not u.served) units then Dom_html.window##alert (Js.string "Servi tutte le unità e svuota la bozza prima del conto.") else (let bid = st.next_bill in st.next_bill <- bid + 1; v.bills <- Some [{ bid; units; paid = false }]; render ()))))));
    let kitchen = section root "Cucina" in
    let orders = List.concat_map (fun v -> List.map (fun o -> (v, o)) v.orders) st.visits |> List.sort (fun (_, a) (_, b) -> compare a.number b.number) in
    List.iter (fun (v, o) -> List.iter (fun l -> if List.exists (fun u -> not u.served) l.units then (p kitchen (Printf.sprintf "#%d — %s — %s × %d — %s — %s" o.number v.table.name l.label (List.length l.units) l.note (stage_name l.stage)); match l.stage with Ready -> () | Waiting -> button kitchen "Inizia preparazione" (fun () -> l.stage <- Preparing; render ()) | Preparing -> button kitchen "Segna pronta" (fun () -> l.stage <- Ready; render ()))) o.lines) orders;
    let payment = section root "Pagamento" in
    List.iter (fun v -> match v.bills with None -> () | Some bills ->
      let box = section payment v.table.name in
      button box "Nuovo conto" (fun () -> let bid = st.next_bill in st.next_bill <- bid + 1; v.bills <- Some (bills @ [{ bid; units = []; paid = false }]); render ());
      List.iter (fun b ->
        let area = section box (Printf.sprintf "Conto %d — %s%s" b.bid (money (total b.units)) (if b.paid then " — pagato" else "")) in
        List.iter (fun u ->
          let row = el "div" in append area row; add_text row (Printf.sprintf "%s #%d — %s " u.dish_name u.uid (money u.price));
          if not b.paid then List.iter (fun target -> if target.bid <> b.bid && not target.paid then button row (Printf.sprintf "Sposta al conto %d" target.bid) (fun () -> b.units <- List.filter (fun x -> x.uid <> u.uid) b.units; target.units <- target.units @ [u]; render ())) bills) b.units;
        if not b.paid && b.units <> [] then button area ("Paga " ^ money (total b.units)) (fun () -> b.paid <- true; render ())) bills;
      p box ("Totale visita: " ^ money (total (all_units v)));
      if List.for_all (fun b -> b.paid || b.units = []) bills && List.for_all (fun u -> List.exists (fun b -> b.paid && List.exists (fun x -> x.uid = u.uid) b.units) bills) (all_units v) then button box "Chiudi visita" (fun () -> let summary = Printf.sprintf "Ultima visita: %d coperti, %d unità, totale %s." v.covers (List.length (all_units v)) (money (total (all_units v))) in st.summaries <- (v.table.id, summary) :: List.remove_assoc v.table.id st.summaries; st.visits <- List.filter (fun x -> x != v) st.visits; render ())) st.visits
  in render ()
