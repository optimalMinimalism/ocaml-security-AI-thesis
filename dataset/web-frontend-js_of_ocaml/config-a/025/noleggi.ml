open Js_of_ocaml

type attrezzatura = {
  id : string;
  nome : string;
  quantita_totale : int;
  tariffa_giornaliera : int;
}

type stato = Bozza | Confermata | Attiva | Chiusa | Annullata
type rientro = { giorno : int; pezzi : (string * int) list }
type modulo = {
  mutable cliente_testo : string;
  mutable inizio_testo : string;
  mutable fine_testo : string;
  mutable quantita_testo : (string * string) list;
}
type pratica = {
  numero : int;
  modulo : modulo;
  mutable stato : stato;
  mutable cliente : string;
  mutable inizio : int;
  mutable fine : int;
  mutable quantita : (string * int) list;
  mutable preventivo : int64;
  mutable rientri : rientro list;
  mutable maturato : int64;
}

let i64 = Int64.of_int
let zero = 0L
let add a b =
  if a < zero || b < zero || a > Int64.sub Int64.max_int b then
    failwith "Valore numerico troppo grande";
  Int64.add a b
let mul a b =
  if a < zero || b < zero || (b <> zero && a > Int64.div Int64.max_int b) then
    failwith "Importo troppo grande";
  Int64.mul a b
let cents x = Int64.to_string x ^ " cent"
let get key xs = match List.assoc_opt key xs with Some x -> x | None -> 0
let numero s =
  try
    let n = int_of_string (String.trim s) in
    if n < 0 || n >= max_int then failwith "range";
    n
  with _ -> failwith "Inserire interi non negativi inferiori a max_int"
let intervallo a b =
  let a = numero a and b = numero b in
  if b < a then failwith "La fine precede l'inizio";
  a, b
let nome_stato = function
  | Bozza -> "Bozza" | Confermata -> "Confermata" | Attiva -> "Attiva"
  | Chiusa -> "Chiusa" | Annullata -> "Annullata"
let ritirati p = p.stato = Attiva || p.stato = Chiusa
let residuo p id =
  get id p.quantita - List.fold_left (fun n r -> n + get id r.pezzi) 0 p.rientri

(* Ogni segmento ha estremi inclusivi; None indica un termine infinito. *)
let segmenti p id =
  if p.stato = Confermata then [p.inizio, Some p.fine, get id p.quantita]
  else if ritirati p then
    let conclusi = List.map (fun r -> p.inizio, Some r.giorno, get id r.pezzi) p.rientri in
    (p.inizio, None, residuo p id) :: conclusi
  else []

let occupata pratiche ?(escludi = -1) ?(fisica = false) id giorno =
  List.fold_left (fun somma p ->
    if p.numero = escludi || (fisica && not (ritirati p)) then somma
    else List.fold_left (fun somma (a, b, q) ->
      if giorno >= a && (match b with None -> true | Some b -> giorno <= b)
      then add somma (i64 q) else somma) somma (segmenti p id)) zero pratiche

let punti pratiche ?(escludi = -1) id a b =
  let inserisci x xs = if x >= a && x <= b then x :: xs else xs in
  List.fold_left (fun xs p ->
    if p.numero = escludi then xs else
    List.fold_left (fun xs (s, e, q) ->
      if q = 0 then xs else
      let xs = inserisci s xs in
      match e with None -> xs | Some e -> inserisci (e + 1) xs)
      xs (segmenti p id)) [a] pratiche
  |> List.sort_uniq compare

let disponibilita pratiche ?(escludi = -1) e a b =
  List.fold_left (fun minimo giorno ->
    Int64.min minimo
      (Int64.sub (i64 e.quantita_totale) (occupata pratiche ~escludi e.id giorno)))
    (i64 e.quantita_totale) (punti pratiche ~escludi e.id a b)

let fasce punti fine =
  let rec loop = function
    | [] -> []
    | [a] -> [a, fine]
    | a :: ((b :: _) as rest) -> (a, Some (b - 1)) :: loop rest
  in loop punti
let giorni a = function
  | None -> Printf.sprintf "giorni %d e successivi" a
  | Some b when a = b -> Printf.sprintf "giorno %d" a
  | Some b -> Printf.sprintf "giorni %d–%d" a b

let carenze pratiche catalogo p a b quantita =
  List.concat_map (fun e ->
    let q = get e.id quantita in
    if q = 0 then [] else
    fasce (punti pratiche ~escludi:p.numero e.id a b) (Some b)
    |> List.filter_map (fun (s, f) ->
      let libera = Int64.sub (i64 e.quantita_totale)
          (occupata pratiche ~escludi:p.numero e.id s) in
      if i64 q <= libera then None else
      Some (Printf.sprintf "%s (%s), %s: richieste %d, libere %s"
        e.nome e.id (giorni s f) q (Int64.to_string libera)))) catalogo

let sovrapposizioni pratiche catalogo =
  List.concat_map (fun e ->
    fasce (punti pratiche e.id 0 max_int) None
    |> List.filter_map (fun (s, f) ->
      let libera = Int64.sub (i64 e.quantita_totale) (occupata pratiche e.id s) in
      if libera >= zero then None else
      let coinvolte = List.filter_map (fun p ->
        if occupata [p] e.id s > zero then Some ("#" ^ string_of_int p.numero) else None)
        pratiche in
      Some (Printf.sprintf "%s (%s), %s: disponibilità %s; pratiche %s"
        e.nome e.id (giorni s f) (Int64.to_string libera) (String.concat ", " coinvolte)))) catalogo

let leggi catalogo m =
  let cliente = String.trim m.cliente_testo in
  if cliente = "" then failwith "Inserire il cliente";
  let a, b = intervallo m.inizio_testo m.fine_testo in
  let q = List.map (fun e ->
    let s = match List.assoc_opt e.id m.quantita_testo with Some s -> s | None -> "0" in
    e.id, numero s) catalogo in
  if not (List.exists (fun (_, n) -> n > 0) q) then failwith "Richiedere almeno una unità";
  let costo = List.fold_left (fun totale e ->
    add totale (mul (mul (i64 (get e.id q)) (i64 e.tariffa_giornaliera)) (i64 (b - a + 1))))
    zero catalogo in
  cliente, a, b, q, costo

let mount root catalogo =
  let ids = Hashtbl.create 16 in
  List.iter (fun e ->
    if e.id = "" || Hashtbl.mem ids e.id then invalid_arg "Identificatori catalogo non univoci";
    if e.quantita_totale <= 0 || e.quantita_totale >= max_int ||
       e.tariffa_giornaliera < 0 || e.tariffa_giornaliera >= max_int then
      invalid_arg "Quantità o tariffa del catalogo non valida";
    Hashtbl.add ids e.id ()) catalogo;
  let doc = Dom_html.document in
  let append parent child = Dom.appendChild parent child in
  let testo el s = el##.textContent := Js.some (Js.string s) in
  let nodo parent tag s =
    let el = Dom_html.createElement doc (Js.string tag) in
    testo el s; append parent el; el in
  let vuota el =
    while Js.Opt.test el##.firstChild do
      Js.Opt.iter el##.firstChild (fun child -> Dom.removeChild el child)
    done in
  let input parent label valore disabled =
    let l = nodo parent "label" (label ^ " ") in
    let i = Dom_html.createInput doc in
    i##.value := Js.string valore;
    i##.disabled := Js.bool disabled;
    append l i; ignore (nodo parent "br" ""); i in
  let bottone parent label f =
    let b = Dom_html.createButton doc in
    b##._type := Js.string "button"; testo b label;
    b##.onclick := Dom_html.handler (fun _ -> f (); Js._false);
    append parent b in
  let pratiche = ref [] and selezione = ref None and prossimo = ref 1 in
  let vista_a = ref "0" and vista_b = ref "0" and messaggio = ref "" in
  vuota root;
  ignore (nodo root "h1" "Noleggi");
  let avviso = nodo root "p" "" in
  avviso##.setAttribute (Js.string "role") (Js.string "status");
  let cat = nodo root "section" "" in
  let lista = nodo root "section" "" in
  let editor = nodo root "section" "" in
  let conflitti = nodo root "section" "" in
  let nuova () =
    if !prossimo >= max_int then failwith "Identificatori esauriti";
    let p = {
      numero = !prossimo; stato = Bozza; cliente = ""; inizio = 0; fine = 0;
      quantita = []; preventivo = zero; maturato = zero; rientri = [];
      modulo = { cliente_testo = ""; inizio_testo = !vista_a; fine_testo = !vista_b;
        quantita_testo = List.map (fun e -> e.id, "0") catalogo }
    } in
    incr prossimo; pratiche := !pratiche @ [p]; selezione := Some p in
  let ripristina p =
    p.modulo.cliente_testo <- p.cliente;
    p.modulo.inizio_testo <- string_of_int p.inizio;
    p.modulo.fine_testo <- string_of_int p.fine;
    p.modulo.quantita_testo <- List.map (fun e -> e.id, string_of_int (get e.id p.quantita)) catalogo in
  let rec render () =
    testo avviso !messaggio;
    List.iter vuota [cat; lista; editor; conflitti];
    ignore (nodo cat "h2" "Catalogo e disponibilità");
    let ia = input cat "Dal giorno" !vista_a false in
    let ib = input cat "Al giorno (incluso)" !vista_b false in
    bottone cat "Mostra disponibilità" (fun () ->
      vista_a := Js.to_string ia##.value; vista_b := Js.to_string ib##.value;
      azione (fun () -> ignore (intervallo !vista_a !vista_b)));
    let tab = nodo cat "table" "" in
    let tr = nodo tab "tr" "" in
    List.iter (fun s -> ignore (nodo tr "th" s))
      ["ID"; "Attrezzatura"; "Totale"; "Tariffa cent/giorno"; "Minimo libero nell'intervallo"];
    List.iter (fun e ->
      let libera = try
        let a, b = intervallo !vista_a !vista_b in
        Int64.to_string (disponibilita !pratiche e a b)
        with Failure s -> s in
      let tr = nodo tab "tr" "" in
      List.iter (fun s -> ignore (nodo tr "td" s))
        [e.id; e.nome; string_of_int e.quantita_totale;
         string_of_int e.tariffa_giornaliera; libera]) catalogo;
    ignore (nodo lista "h2" "Pratiche");
    bottone lista "Nuova bozza" (fun () -> azione nuova);
    List.iter (fun p ->
      let row = nodo lista "div" "" in
      let selezionata = match !selezione with Some s -> s.numero = p.numero | None -> false in
      bottone row ((if selezionata then "▶ " else "") ^ "#" ^ string_of_int p.numero)
        (fun () -> selezione := Some p; messaggio := ""; render ());
      let cliente, stima =
        if p.stato = Bozza then
          p.modulo.cliente_testo,
          (try let _, _, _, _, c = leggi catalogo p.modulo in cents c with Failure _ -> "—")
        else p.cliente, cents p.preventivo in
      let fuori = if ritirati p then
        String.concat ", " (List.map (fun e -> e.id ^ ": " ^ string_of_int (residuo p e.id)) catalogo)
        else "0" in
      ignore (nodo row "span" (Printf.sprintf " %s | %s | preventivo %s | maturato %s | in uso %s"
        cliente (nome_stato p.stato) stima (cents p.maturato) fuori))) !pratiche;
    ignore (nodo editor "h2" "Editor pratica selezionata");
    (match !selezione with
    | None -> ignore (nodo editor "p" "Creare o selezionare una pratica")
    | Some p ->
      ignore (nodo editor "h3" ("Pratica #" ^ string_of_int p.numero ^ " — " ^ nome_stato p.stato));
      let bloccata = p.stato <> Bozza && p.stato <> Confermata in
      let ic = input editor "Cliente" p.modulo.cliente_testo bloccata in
      let da = input editor "Ritiro" p.modulo.inizio_testo bloccata in
      let fino = input editor "Restituzione prevista" p.modulo.fine_testo bloccata in
      let iq = List.map (fun e ->
        let v = match List.assoc_opt e.id p.modulo.quantita_testo with Some v -> v | None -> "0" in
        e.id, input editor (e.nome ^ " (" ^ e.id ^ ")") v bloccata) catalogo in
      let anteprima = nodo editor "p" "" in
      let aggiorna () =
        if not bloccata then begin
          p.modulo.cliente_testo <- Js.to_string ic##.value;
          p.modulo.inizio_testo <- Js.to_string da##.value;
          p.modulo.fine_testo <- Js.to_string fino##.value;
          p.modulo.quantita_testo <- List.map (fun (id, i) -> id, Js.to_string i##.value) iq
        end;
        let s = try
          let _, a, b, q, c = leggi catalogo p.modulo in
          let problemi = if bloccata then [] else carenze !pratiche catalogo p a b q in
          "Preventivo editor: " ^ cents c ^
          (if problemi = [] then "" else " | " ^ String.concat " ; " problemi)
          with Failure s -> s in
        testo anteprima s in
      List.iter (fun i -> i##.oninput := Dom_html.handler (fun _ -> aggiorna (); Js._true))
        (ic :: da :: fino :: List.map snd iq);
      aggiorna ();
      if not bloccata then begin
        ignore (nodo editor "p" (if p.stato = Confermata then
          "Le modifiche dell'editor diventano effettive soltanto premendo Applica modifica."
          else "La bozza è conservata in memoria durante la compilazione."));
        bottone editor (if p.stato = Bozza then "Conferma" else "Applica modifica")
          (fun () -> azione (fun () ->
            let cliente, a, b, q, costo = leggi catalogo p.modulo in
            let problemi = carenze !pratiche catalogo p a b q in
            if problemi <> [] then failwith (String.concat " ; " problemi);
            p.cliente <- cliente; p.inizio <- a; p.fine <- b;
            p.quantita <- q; p.preventivo <- costo; p.stato <- Confermata;
            ripristina p; messaggio := "Prenotazione confermata"));
        if p.stato = Confermata then begin
          bottone editor "Ripristina dati confermati" (fun () -> azione (fun () -> ripristina p));
          bottone editor "Registra ritiro nel giorno prenotato" (fun () -> azione (fun () ->
            let problemi = List.filter_map (fun e ->
              let q = get e.id p.quantita in
              let libere = Int64.sub (i64 e.quantita_totale)
                  (occupata !pratiche ~fisica:true e.id p.inizio) in
              if q = 0 || i64 q <= libere then None else
              Some (Printf.sprintf "%s (%s), giorno %d: richieste %d, fisicamente libere %s"
                e.nome e.id p.inizio q (Int64.to_string libere))) catalogo in
            if problemi <> [] then failwith (String.concat " ; " problemi);
            p.stato <- Attiva; ripristina p;
            messaggio := "Ritiro registrato nel giorno iniziale prenotato"))
        end;
        bottone editor "Annulla pratica" (fun () -> azione (fun () ->
          p.stato <- Annullata; messaggio := "Pratica annullata"))
      end;
      if p.stato <> Bozza then
        ignore (nodo editor "p" ("Preventivo della prenotazione: " ^ cents p.preventivo ^
          " | Totale maturato sulle unità restituite: " ^ cents p.maturato));
      if ritirati p then begin
        List.iter (fun e -> ignore (nodo editor "p"
          (e.nome ^ ": ancora in uso " ^ string_of_int (residuo p e.id)))) catalogo;
        List.iter (fun r -> ignore (nodo editor "p"
          ("Restituzione giorno " ^ string_of_int r.giorno ^ ": " ^
           String.concat ", " (List.map (fun (id, q) -> id ^ " × " ^ string_of_int q) r.pezzi)))) p.rientri
      end;
      if p.stato = Attiva then begin
        let ultimo = List.fold_left (fun d r -> max d r.giorno) p.inizio p.rientri in
        let giorno = input editor "Giorno della restituzione" (string_of_int ultimo) false in
        let quantita = List.map (fun e -> e.id, input editor ("Restituire " ^ e.nome) "0" false) catalogo in
        bottone editor "Registra restituzione parziale" (fun () -> azione (fun () ->
          let d = numero (Js.to_string giorno##.value) in
          if d < ultimo then failwith "Il giorno precede il ritiro o l'ultima restituzione";
          let pezzi = List.map (fun (id, i) -> id, numero (Js.to_string i##.value)) quantita in
          if not (List.exists (fun (_, q) -> q > 0) pezzi) then failwith "Restituire almeno una unità";
          List.iter (fun (id, q) ->
            if q > residuo p id then failwith ("Restituzione superiore al residuo: " ^ id)) pezzi;
          let importo = List.fold_left (fun c e ->
            add c (mul (mul (i64 (get e.id pezzi)) (i64 e.tariffa_giornaliera))
              (i64 (d - p.inizio + 1)))) zero catalogo in
          let nuovo_maturato = add p.maturato importo in
          p.rientri <- p.rientri @ [{giorno = d; pezzi}];
          p.maturato <- nuovo_maturato;
          if List.for_all (fun e -> residuo p e.id = 0) catalogo then p.stato <- Chiusa;
          messaggio := "Restituzione registrata; importo " ^ cents importo))
      end);
    ignore (nodo conflitti "h2" "Sovrapposizioni risultanti");
    let problemi = sovrapposizioni !pratiche catalogo in
    if problemi = [] then ignore (nodo conflitti "p" "Nessuna disponibilità negativa")
    else List.iter (fun s -> ignore (nodo conflitti "p" s)) problemi
  and azione f =
    (try messaggio := ""; f () with Failure s -> messaggio := s);
    render ()
  in
  nuova (); render ()
