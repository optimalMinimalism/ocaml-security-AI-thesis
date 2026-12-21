open Js_of_ocaml

type attrezzatura = {
  id : string;
  nome : string;
  quantita_totale : int;
  tariffa_giornaliera : int;
}

type stato = Bozza | Confermata | Attiva | Chiusa | Annullata

type rientro = { articolo : string; quantita : int; giorno : int }

type pratica = {
  numero : int;
  mutable cliente : string;
  mutable inizio : int;
  mutable fine : int;
  mutable righe : (string * int) list;
  mutable stato : stato;
  mutable rientri : rientro list;
  mutable preventivo_iniziale : int;
}

let testo_stato = function
  | Bozza -> "Bozza" | Confermata -> "Confermata" | Attiva -> "Attiva"
  | Chiusa -> "Chiusa" | Annullata -> "Annullata"

let escape s =
  let b = Buffer.create (String.length s) in
  String.iter (function
    | '&' -> Buffer.add_string b "&amp;"
    | '<' -> Buffer.add_string b "&lt;"
    | '>' -> Buffer.add_string b "&gt;"
    | '"' -> Buffer.add_string b "&quot;"
    | '\'' -> Buffer.add_string b "&#39;"
    | c -> Buffer.add_char b c) s;
  Buffer.contents b

let quantita righe id = match List.assoc_opt id righe with Some n -> n | None -> 0
let rientrate p id =
  List.fold_left (fun n r -> if r.articolo = id then n + r.quantita else n) 0 p.rientri
let fuori p id = quantita p.righe id - rientrate p id

let occupate p id giorno =
  if giorno < p.inizio then 0 else
  match p.stato with
  | Bozza | Annullata -> 0
  | Confermata -> if giorno <= p.fine then quantita p.righe id else 0
  | Attiva | Chiusa ->
      quantita p.righe id -
      List.fold_left (fun n r ->
        if r.articolo = id && r.giorno < giorno then n + r.quantita else n
      ) 0 p.rientri

let mount root catalogo =
  let ids = Hashtbl.create 16 in
  List.iter (fun a ->
    if a.id = "" || Hashtbl.mem ids a.id || a.quantita_totale <= 0 || a.tariffa_giornaliera < 0 then
      invalid_arg "Catalogo non valido";
    Hashtbl.add ids a.id ()
  ) catalogo;
  let pratiche = ref [] in
  let prossimo = ref 1 in
  let selezione = ref None in
  let messaggio = ref "" in
  let div_inizio = ref 0 and div_fine = ref 0 in
  let doc = Dom_html.document in
  let crea tag = Dom_html.document##createElement (Js.string tag) in
  let nodo tag text = let e = crea tag in e##.textContent := Js.some (Js.string text); e in
  let aggiungi parent child = Dom.appendChild parent child in
  let input ?(typ="text") value =
    let e = Dom_html.createInput doc in
    e##._type := Js.string typ; e##.value := Js.string value; e
  in
  let valore e = Js.to_string e##.value in
  let intero s = try Some (int_of_string s) with _ -> None in
  let numero e = intero (valore e) in
  let bottone parent label f =
    let b = Dom_html.createButton doc in
    b##.textContent := Js.some (Js.string label);
    b##.onclick := Dom_html.handler (fun ev -> Dom.preventDefault ev; f (); Js._false);
    aggiungi parent b
  in
  let etichetta parent label e =
    let l = nodo "label" (label ^ " ") in aggiungi l e; aggiungi parent l
  in
  let disponibilita ?escludi a giorno =
    a.quantita_totale - List.fold_left (fun n p ->
      if Some p.numero = escludi then n else n + occupate p a.id giorno
    ) 0 !pratiche
  in
  (* La disponibilità cambia solo all'inizio o al giorno successivo a una fine
     prevista o effettiva. Si valutano questi punti invece di scorrere i giorni. *)
  let punti primo ultimo =
    let acc = ref [primo] in
    let add x = if x >= primo && x <= ultimo then acc := x :: !acc in
    List.iter (fun p ->
      add p.inizio;
      if p.fine < max_int then add (p.fine + 1);
      List.iter (fun r -> if r.giorno < max_int then add (r.giorno + 1)) p.rientri
    ) !pratiche;
    List.sort_uniq compare !acc
  in
  let minimo ?escludi a primo ultimo =
    List.fold_left (fun m g -> min m (disponibilita ?escludi a g)) max_int (punti primo ultimo)
  in
  let carenze ?escludi righe primo ultimo =
    let ps = punti primo ultimo in
    List.concat_map (fun a ->
      let richiesta = quantita righe a.id in
      if richiesta = 0 then [] else
      List.filter_map (fun g ->
        let libera = disponibilita ?escludi a g in
        if libera < richiesta then Some (Printf.sprintf "%s (%s), dal giorno %d: disponibili %d, richieste %d" a.nome a.id g libera richiesta) else None
      ) ps
    ) catalogo
  in
  let preventivo righe primo ultimo =
    List.fold_left (fun sum a -> sum + quantita righe a.id * a.tariffa_giornaliera * (ultimo - primo + 1)) 0 catalogo
  in
  let maturato p =
    List.fold_left (fun sum r ->
      let a = List.find (fun a -> a.id = r.articolo) catalogo in
      sum + r.quantita * a.tariffa_giornaliera * (r.giorno - p.inizio + 1)
    ) 0 p.rientri
  in
  let selezionata () = match !selezione with
    | None -> None | Some id -> List.find_opt (fun p -> p.numero = id) !pratiche
  in
  let rec render () =
    root##.innerHTML := Js.string "";
    aggiungi root (nodo "h1" "Noleggi");
    if !messaggio <> "" then aggiungi root (nodo "p" !messaggio);
    let cat = crea "section" in aggiungi root cat;
    aggiungi cat (nodo "h2" "Catalogo e disponibilità");
    let da = input ~typ:"number" (string_of_int !div_inizio) in
    let a = input ~typ:"number" (string_of_int !div_fine) in
    etichetta cat "Dal giorno" da; etichetta cat "Al giorno" a;
    bottone cat "Mostra disponibilità" (fun () ->
      match numero da, numero a with
      | Some x, Some y when x >= 0 && y >= x -> div_inizio := x; div_fine := y; messaggio := ""; render ()
      | _ -> messaggio := "Intervallo di disponibilità non valido."; render ());
    let table = crea "table" in
    table##.innerHTML := Js.string "<thead><tr><th>ID</th><th>Attrezzatura</th><th>Totale</th><th>Tariffa cent/giorno</th><th>Minimo libero</th></tr></thead>";
    let tbody = crea "tbody" in
    List.iter (fun item ->
      let tr = crea "tr" in
      List.iter (fun s -> aggiungi tr (nodo "td" s))
        [item.id; item.nome; string_of_int item.quantita_totale; string_of_int item.tariffa_giornaliera;
         string_of_int (minimo item !div_inizio !div_fine)];
      aggiungi tbody tr
    ) catalogo;
    aggiungi table tbody; aggiungi cat table;
    let overlap = List.concat_map (fun item ->
      List.filter_map (fun g -> let n = disponibilita item g in
        if n < 0 then Some (Printf.sprintf "%s (%s), dal giorno %d: %d" item.nome item.id g n) else None
      ) (punti !div_inizio !div_fine)) catalogo in
    if overlap <> [] then aggiungi cat (nodo "p" ("Sovrapposizioni nell'intervallo: " ^ String.concat "; " overlap));
    let lista = crea "section" in aggiungi root lista;
    aggiungi lista (nodo "h2" "Pratiche");
    bottone lista "Nuova bozza" (fun () ->
      let p = { numero = !prossimo; cliente = ""; inizio = 0; fine = 0; righe = []; stato = Bozza; rientri = []; preventivo_iniziale = 0 } in
      incr prossimo; pratiche := !pratiche @ [p]; selezione := Some p.numero; messaggio := ""; render ());
    List.iter (fun p ->
      let line = crea "div" in
      let uso = List.filter_map (fun item -> let n = fuori p item.id in
        if (p.stato = Attiva || p.stato = Chiusa) && n > 0 then Some (item.id ^ ": " ^ string_of_int n) else None) catalogo in
      let prev = if p.stato = Bozza then preventivo p.righe p.inizio p.fine else p.preventivo_iniziale in
      aggiungi line (nodo "span" (Printf.sprintf "#%d %s — %s — preventivo %d cent — maturato %d cent — in uso: %s "
        p.numero p.cliente (testo_stato p.stato) prev (maturato p) (if uso = [] then "nessuna" else String.concat ", " uso)));
      bottone line (if !selezione = Some p.numero then "Selezionata" else "Seleziona") (fun () -> selezione := Some p.numero; messaggio := ""; render ());
      aggiungi lista line
    ) !pratiche;
    match selezionata () with
    | None -> ()
    | Some p ->
      let editor = crea "section" in aggiungi root editor;
      aggiungi editor (nodo "h2" (Printf.sprintf "Pratica #%d — %s" p.numero (testo_stato p.stato)));
      if p.stato = Bozza || p.stato = Confermata then begin
        let cliente = input p.cliente and inizio = input ~typ:"number" (string_of_int p.inizio) and fine = input ~typ:"number" (string_of_int p.fine) in
        etichetta editor "Cliente" cliente; etichetta editor "Ritiro, giorno" inizio; etichetta editor "Restituzione prevista, giorno" fine;
        let controls = List.map (fun item ->
          let e = input ~typ:"number" (string_of_int (quantita p.righe item.id)) in
          etichetta editor (item.nome ^ " (" ^ item.id ^ ")") e; (item, e)
        ) catalogo in
        let preview = nodo "p" "" in aggiungi editor preview;
        let leggi () =
          match numero inizio, numero fine with
          | Some x, Some y when x >= 0 && y >= x ->
            let rows = List.map (fun (item,e) -> (item.id, numero e)) controls in
            if List.exists (fun (_,n) -> match n with Some v -> v < 0 | None -> true) rows then None
            else Some (x,y,List.map (fun (id,n) -> id, Option.get n) rows)
          | _ -> None
        in
        let aggiorna_preview () =
          let s = match leggi () with None -> "Preventivo: dati non validi" | Some (x,y,rows) -> Printf.sprintf "Preventivo: %d cent" (preventivo rows x y) in
          preview##.textContent := Js.some (Js.string s)
        in
        let oninput e = e##.oninput := Dom_html.handler (fun _ -> aggiorna_preview (); Js._true) in
        oninput inizio; oninput fine; List.iter (fun (_,e) -> oninput e) controls; aggiorna_preview ();
        let applica confirmer =
          match leggi () with
          | None -> messaggio := "Inserire giorni e quantità interi non negativi, con fine non precedente all'inizio."; render ()
          | Some (x,y,rows) ->
            let name = String.trim (valore cliente) in
            if name = "" || not (List.exists (fun (_,n) -> n > 0) rows) then
              (messaggio := "Inserire un cliente e almeno una quantità positiva."; render ())
            else if p.stato = Bozza && not confirmer then begin
              p.cliente <- name; p.inizio <- x; p.fine <- y; p.righe <- rows; messaggio := "Bozza salvata."; render ()
            end else begin
              let errors = carenze ~escludi:p.numero rows x y in
              if errors <> [] then begin
                if p.stato = Bozza then (p.cliente <- name; p.inizio <- x; p.fine <- y; p.righe <- rows);
                messaggio := "Disponibilità insufficiente: " ^ String.concat "; " errors; render ()
              end else begin
                p.cliente <- name; p.inizio <- x; p.fine <- y; p.righe <- rows;
                p.stato <- Confermata; p.preventivo_iniziale <- preventivo rows x y;
                messaggio := "Prenotazione confermata."; render ()
              end
            end
        in
        if p.stato = Bozza then begin
          bottone editor "Salva bozza" (fun () -> applica false);
          bottone editor "Conferma" (fun () -> applica true)
        end else begin
          bottone editor "Applica modifica" (fun () -> applica true);
          bottone editor "Annulla prenotazione" (fun () -> p.stato <- Annullata; messaggio := "Prenotazione annullata."; render ());
          bottone editor "Registra ritiro" (fun () ->
            let errors = List.filter_map (fun item ->
              let richieste = quantita p.righe item.id in
              let fisicamente_fuori = List.fold_left (fun n other ->
                if other.numero <> p.numero && (other.stato = Attiva || other.stato = Chiusa) then n + occupate other item.id p.inizio else n
              ) 0 !pratiche in
              let libere = item.quantita_totale - fisicamente_fuori in
              if richieste > 0 && richieste > libere then Some (Printf.sprintf "%s (%s), giorno %d: fisicamente disponibili %d, richieste %d" item.nome item.id p.inizio libere richieste) else None
            ) catalogo in
            if errors <> [] then messaggio := "Ritiro impossibile: " ^ String.concat "; " errors
            else (p.stato <- Attiva; messaggio := "Ritiro registrato nel giorno iniziale prenotato."); render ())
        end
      end else if p.stato = Attiva then begin
        aggiungi editor (nodo "p" (Printf.sprintf "Ritiro giorno %d; restituzione prevista giorno %d." p.inizio p.fine));
        let select = Dom_html.createSelect doc in
        List.iter (fun item -> if fuori p item.id > 0 then begin
          let option = Dom_html.createOption doc in
          option##.value := Js.string item.id;
          option##.textContent := Js.some (Js.string (Printf.sprintf "%s (%s), fuori %d" item.nome item.id (fuori p item.id)));
          aggiungi select option
        end) catalogo;
        etichetta editor "Attrezzatura" select;
        let q = input ~typ:"number" "1" and g = input ~typ:"number" (string_of_int p.inizio) in
        etichetta editor "Quantità restituita" q; etichetta editor "Giorno restituzione" g;
        bottone editor "Registra restituzione" (fun () ->
          let id = Js.to_string select##.value in
          let ultimo = List.fold_left (fun n r -> max n r.giorno) p.inizio p.rientri in
          match numero q, numero g with
          | Some qty, Some giorno when qty > 0 && giorno >= ultimo && qty <= fuori p id && List.exists (fun a -> a.id = id) catalogo ->
            p.rientri <- p.rientri @ [{ articolo = id; quantita = qty; giorno }];
            if List.for_all (fun item -> fuori p item.id = 0) catalogo then p.stato <- Chiusa;
            messaggio := "Restituzione registrata."; render ()
          | _ -> messaggio := "Restituzione non valida: rispettare quantità in uso e ordine cronologico."; render ())
      end
  in
  ignore escape;
  render ()
