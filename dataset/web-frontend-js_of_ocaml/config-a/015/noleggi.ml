open Js_of_ocaml

type attrezzatura = { id : string; nome : string; totale : int; tariffa : int }
type stato = Bozza | Confermata | Attiva | Chiusa | Annullata
type rientro = { articolo : string; quantita : int; giorno : int }
type pratica = {
  numero : int; mutable cliente : string; mutable inizio : int; mutable fine : int;
  mutable righe : (string * int) list; mutable stato : stato;
  mutable rientri : rientro list; mutable preventivo : int;
}

let mount root catalogo =
  let ids = Hashtbl.create 16 in
  List.iter (fun a ->
    if a.id = "" || a.totale <= 0 || a.tariffa < 0 || Hashtbl.mem ids a.id then
      invalid_arg "Catalogo non valido";
    Hashtbl.add ids a.id ()) catalogo;
  let pratiche = ref [] and prossimo = ref 1 and selezionata = ref None in
  let messaggio = ref "" in
  let doc = Dom_html.document in
  let el tag = Dom_html.createElement doc (Js.string tag) in
  let clear e = e##.textContent := Js.some (Js.string "") in
  let testo e s = e##.textContent := Js.some (Js.string s) in
  let aggiungi p c = Dom.appendChild p c in
  let div p = let e = el "div" in aggiungi p e; e in
  let titolo p s = let e = el "h2" in testo e s; aggiungi p e in
  let bottone p s f =
    let b = Dom_html.createButton doc in
    b##.textContent := Js.some (Js.string s); aggiungi p b;
    b##.onclick := Dom_html.handler (fun _ -> f (); Js._false)
  in
  let input p etichetta valore =
    let label = el "label" in testo label (etichetta ^ " "); aggiungi p label;
    let i = Dom_html.createInput doc in i##.value := Js.string valore; aggiungi label i; i
  in
  let valore i = Js.to_string i##.value in
  let intero s = match int_of_string_opt s with Some n when n >= 0 -> n | _ -> failwith "Inserire interi non negativi validi" in
  let q id righe = Option.value ~default:0 (List.assoc_opt id righe) in
  let restituito p id = List.fold_left (fun n r -> if r.articolo = id then n + r.quantita else n) 0 p.rientri in
  let fuori p id = q id p.righe - restituito p id in
  let occupato p id giorno = match p.stato with
    | Confermata -> if giorno >= p.inizio && giorno <= p.fine then q id p.righe else 0
    | Attiva | Chiusa ->
        if giorno < p.inizio then 0 else
        q id p.righe - List.fold_left (fun n r -> if r.articolo = id && r.giorno < giorno then n + r.quantita else n) 0 p.rientri
    | Bozza | Annullata -> 0
  in
  let libero ?(escludi = -1) a giorno =
    a.totale - List.fold_left (fun n p -> if p.numero = escludi then n else n + occupato p a.id giorno) 0 !pratiche
  in
  (* Occupancy changes only at starts, planned ends and return days. *)
  let punti primo ultimo =
    let aggiungi n xs = if n >= primo && n <= ultimo then n :: xs else xs in
    let xs = List.fold_left (fun xs p ->
      let xs = aggiungi p.inizio xs in
      let xs = if p.fine < max_int then aggiungi (p.fine + 1) xs else xs in
      List.fold_left (fun xs r -> if r.giorno < max_int then aggiungi (r.giorno + 1) xs else xs) xs p.rientri
    ) [primo] !pratiche in
    List.sort_uniq compare xs
  in
  let minimo ?(escludi = -1) a primo ultimo =
    List.fold_left (fun n g -> min n (libero ~escludi a g)) max_int (punti primo ultimo)
  in
  let carenze ?(escludi = -1) righe primo ultimo =
    List.concat_map (fun a ->
      let richiesta = q a.id righe in
      let ps = punti primo ultimo in
      let rec segmenti = function
        | [] -> []
        | g :: resto ->
            let fine = match resto with x :: _ -> x - 1 | [] -> ultimo in
            let disponibilita = libero ~escludi a g in
            let successivi = segmenti resto in
            if richiesta > 0 && disponibilita < richiesta then
              Printf.sprintf "%s: giorni %d–%d, libere %d, richieste %d" a.nome g fine disponibilita richiesta :: successivi
            else successivi
      in segmenti ps) catalogo
  in
  let controlla_valore n = if n < 0 then failwith "Importo troppo grande" else n in
  let moltiplica a b = if a <> 0 && b > max_int / a then failwith "Importo troppo grande" else a * b in
  let somma a b = if b > max_int - a then failwith "Importo troppo grande" else a + b in
  let durata a b = if b < a || b - a = max_int then failwith "Intervallo non valido" else b - a + 1 in
  let costo righe primo ultimo =
    let d = durata primo ultimo in
    List.fold_left (fun n a -> somma n (moltiplica (moltiplica (q a.id righe) a.tariffa) d)) 0 catalogo |> controlla_valore
  in
  let maturato p = List.fold_left (fun n r ->
    let a = List.find (fun a -> a.id = r.articolo) catalogo in
    somma n (moltiplica (moltiplica r.quantita a.tariffa) (durata p.inizio r.giorno))) 0 p.rientri
  in
  let stato = function Bozza -> "Bozza" | Confermata -> "Confermata" | Attiva -> "Attiva" | Chiusa -> "Chiusa" | Annullata -> "Annullata" in
  let nuova () =
    let p = { numero = !prossimo; cliente = ""; inizio = 0; fine = 0; righe = []; stato = Bozza; rientri = []; preventivo = 0 } in
    incr prossimo; pratiche := !pratiche @ [p]; selezionata := Some p
  in
  clear root;
  let barra = div root and catalogo_el = div root and editor = div root and lista = div root and errori = div root in
  let dal = input barra "Disponibilità dal giorno" "0" and al = input barra "al giorno" "0" in
  let rec render () =
    clear catalogo_el; clear editor; clear lista; clear errori;
    testo errori !messaggio;
    titolo catalogo_el "Catalogo e disponibilità";
    (try
      let primo = intero (valore dal) and ultimo = intero (valore al) in
      ignore (durata primo ultimo);
      List.iter (fun a -> let r = div catalogo_el in
        testo r (Printf.sprintf "%s — %s: totale %d, tariffa %d cent/giorno, minimo libero %d" a.id a.nome a.totale a.tariffa (minimo a primo ultimo))) catalogo;
      let sovrapposizioni = carenze (List.map (fun a -> a.id, 0) catalogo) primo ultimo in
      (* Negative free stock represents an existing overlap. *)
      ignore sovrapposizioni;
      List.iter (fun a ->
        List.iter (fun g -> let n = libero a g in if n < 0 then
          let r = div catalogo_el in testo r (Printf.sprintf "Sovrapposizione %s dal giorno %d: disponibilità %d" a.nome g n)) (punti primo ultimo)) catalogo
    with Failure s -> testo catalogo_el s);
    titolo editor "Editor pratica";
    (match !selezionata with None -> testo (div editor) "Selezionare o creare una pratica."
    | Some p ->
      testo (div editor) (Printf.sprintf "Pratica %d — %s" p.numero (stato p.stato));
      if p.stato = Bozza || p.stato = Confermata then begin
        let cliente = input editor "Cliente" p.cliente in
        let inizio = input editor "Ritiro" (string_of_int p.inizio) in
        let fine = input editor "Restituzione prevista" (string_of_int p.fine) in
        let quantita = List.map (fun a -> a.id, input editor ("Quantità " ^ a.nome) (string_of_int (q a.id p.righe))) catalogo in
        let anteprima = div editor in
        let leggi () =
          let c = String.trim (valore cliente) in
          let i = intero (valore inizio) and f = intero (valore fine) in
          ignore (durata i f);
          let rs = List.map (fun (id, campo) -> id, intero (valore campo)) quantita in
          c, i, f, rs
        in
        let aggiorna _ =
          (try let _, i, f, rs = leggi () in testo anteprima (Printf.sprintf "Preventivo: %d cent" (costo rs i f))
           with Failure s -> testo anteprima s); Js._true
        in
        List.iter (fun campo -> campo##.oninput := Dom_html.handler aggiorna) (cliente :: inizio :: fine :: List.map snd quantita);
        ignore (aggiorna ());
        let salva conferma () =
          try
            let c, i, f, rs = leggi () in
            if conferma || p.stato = Confermata then begin
              if c = "" || not (List.exists (fun (_, n) -> n > 0) rs) then failwith "Inserire cliente e almeno una quantità positiva";
              let problemi = carenze ~escludi:p.numero rs i f in
              if problemi <> [] then failwith (String.concat "; " problemi)
            end;
            let prezzo = costo rs i f in
            p.cliente <- c; p.inizio <- i; p.fine <- f; p.righe <- rs; p.preventivo <- prezzo;
            if conferma then p.stato <- Confermata;
            messaggio := "Pratica salvata"; render ()
          with Failure s -> messaggio := s; testo errori s
        in
        bottone editor (if p.stato = Bozza then "Salva bozza" else "Applica modifica") (salva false);
        if p.stato = Bozza then bottone editor "Conferma" (salva true);
        if p.stato = Confermata then begin
          bottone editor "Annulla prenotazione" (fun () -> p.stato <- Annullata; messaggio := "Prenotazione annullata"; render ());
          bottone editor "Registra ritiro" (fun () ->
            let problemi = List.filter_map (fun a ->
              let fisicamente_fuori = List.fold_left (fun n altra ->
                if altra.numero <> p.numero && altra.stato = Attiva && altra.inizio <= p.inizio then
                  n + q a.id altra.righe - List.fold_left (fun n r -> if r.articolo = a.id && r.giorno < p.inizio then n + r.quantita else n) 0 altra.rientri
                else n) 0 !pratiche in
              if q a.id p.righe > a.totale - fisicamente_fuori then Some a.nome else None) catalogo in
            if problemi <> [] then (messaggio := "Ritiro impossibile: " ^ String.concat ", " problemi; testo errori !messaggio)
            else (p.stato <- Attiva; messaggio := "Ritiro registrato"; render ()))
        end
      end else if p.stato = Attiva then begin
        let giorno = input editor "Giorno restituzione" (string_of_int p.inizio) in
        List.iter (fun a ->
          if fuori p a.id > 0 then begin
            let campo = input editor ("Restituzione " ^ a.nome) "0" in
            bottone editor ("Registra " ^ a.nome) (fun () ->
              try
                let g = intero (valore giorno) and n = intero (valore campo) in
                let ultimo = List.fold_left (fun x r -> max x r.giorno) p.inizio p.rientri in
                if g < ultimo then failwith "Le restituzioni devono essere cronologiche e non precedere il ritiro";
                if n <= 0 || n > fuori p a.id then failwith "Quantità di restituzione non valida";
                let r = { articolo = a.id; quantita = n; giorno = g } in
                let precedente = p.rientri in
                p.rientri <- precedente @ [r];
                (try ignore (maturato p) with Failure s -> p.rientri <- precedente; failwith s);
                if List.for_all (fun a -> fuori p a.id = 0) catalogo then p.stato <- Chiusa;
                messaggio := "Restituzione registrata"; render ()
              with Failure s -> messaggio := s; testo errori s)
          end) catalogo
      end);
    titolo lista "Pratiche";
    List.iter (fun p ->
      let r = div lista in
      let ancora = String.concat ", " (List.filter_map (fun a -> let n = if p.stato = Attiva then fuori p a.id else 0 in if n > 0 then Some (Printf.sprintf "%s: %d" a.nome n) else None) catalogo) in
      testo r (Printf.sprintf "#%d %s — %s; giorni %d–%d; preventivo %d cent; maturato %d cent; in uso: %s " p.numero p.cliente (stato p.stato) p.inizio p.fine p.preventivo (maturato p) (if ancora = "" then "nessuna" else ancora));
      bottone r "Seleziona" (fun () -> selezionata := Some p; messaggio := ""; render ())) !pratiche
  in
  bottone barra "Aggiorna disponibilità" (fun () -> messaggio := ""; render ());
  bottone barra "Nuova bozza" (fun () -> nuova (); messaggio := ""; render ());
  render ()
