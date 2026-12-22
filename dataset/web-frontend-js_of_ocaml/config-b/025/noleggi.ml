open Js_of_ocaml

type attrezzatura = {
  id : string;
  nome : string;
  quantita_totale : int;
  tariffa_giornaliera_centesimi : int;
}

(* Interi decimali arbitrariamente grandi per importi esatti, anche in JS. *)
module Centesimi = struct
  let normalize s =
    let i = ref 0 in
    while !i < String.length s - 1 && s.[!i] = '0' do incr i done;
    String.sub s !i (String.length s - !i)

  let add a b =
    let n = max (String.length a) (String.length b) in
    let out = Bytes.make (n + 1) '0' in
    let carry = ref 0 in
    let digit s i = if i < 0 then 0 else Char.code s.[i] - 48 in
    for k = 0 to n - 1 do
      let v = digit a (String.length a - 1 - k)
        + digit b (String.length b - 1 - k) + !carry in
      Bytes.set out (n - k) (Char.chr (48 + v mod 10));
      carry := v / 10
    done;
    Bytes.set out 0 (Char.chr (48 + !carry));
    normalize (Bytes.to_string out)

  let mul a b =
    let n = String.length a and m = String.length b in
    let out = Array.make (n + m) 0 in
    for i = n - 1 downto 0 do
      for j = m - 1 downto 0 do
        let k = i + j + 1 in
        let v = out.(k) + (Char.code a.[i] - 48) * (Char.code b.[j] - 48) in
        out.(k) <- v mod 10;
        out.(k - 1) <- out.(k - 1) + v / 10
      done
    done;
    normalize (String.init (n + m) (fun i -> Char.chr (48 + out.(i))))

  let cost q rate first last =
    let duration = Int64.(add (sub (of_int last) (of_int first)) 1L) in
    mul (string_of_int q) (mul (string_of_int rate) (Int64.to_string duration))
end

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
}
type modulo = {
  mutable cliente_input : string;
  mutable inizio_input : string;
  mutable fine_input : string;
  quantita_input : (string * string ref) list;
}
type occupazione = {
  articolo_id : string;
  q : int;
  dal : int;
  al : int option;
}

let fail s = raise (Invalid_argument s)
let naturale label s =
  let s = String.trim s in
  if s = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') s)
  then fail (label ^ ": inserire un intero non negativo.");
  match int_of_string_opt s with
  | Some n when n >= 0 -> n
  | _ -> fail (label ^ ": numero oltre il limite degli interi OCaml.")

let nome_stato = function
  | Bozza -> "Bozza" | Confermata -> "Confermata" | Attiva -> "Attiva"
  | Chiusa -> "Chiusa" | Annullata -> "Annullata"

let richiesta p id = Option.value (List.assoc_opt id p.righe) ~default:0
let restituita p id =
  List.fold_left (fun n r -> if r.articolo = id then n + r.quantita else n) 0 p.rientri
let residua p id = richiesta p id - restituita p id

let occupazioni pratiche esclusa =
  List.concat_map (fun p ->
    if Some p.numero = esclusa then [] else
    match p.stato with
    | Bozza | Annullata -> []
    | Confermata -> List.map (fun (id, q) ->
        { articolo_id = id; q; dal = p.inizio; al = Some p.fine }) p.righe
    | Attiva | Chiusa ->
        let finite = List.map (fun r ->
          { articolo_id = r.articolo; q = r.quantita; dal = p.inizio;
            al = Some r.giorno }) p.rientri in
        let aperte = List.filter_map (fun (id, _) ->
          let q = residua p id in
          if q = 0 then None else
          Some { articolo_id = id; q; dal = p.inizio; al = None }) p.righe in
        finite @ aperte
  ) pratiche

let libera a spans giorno =
  List.fold_left (fun n s ->
    if s.articolo_id = a.id && s.dal <= giorno &&
       (match s.al with None -> true | Some fine -> giorno <= fine)
    then Int64.sub n (Int64.of_int s.q) else n
  ) (Int64.of_int a.quantita_totale) spans

(* L'occupazione cambia solo agli estremi: nessun ciclo sui singoli giorni. *)
let intervalli spans primo ultimo =
  let points = List.fold_left (fun acc s ->
    let acc = if s.dal > primo && s.dal <= ultimo then s.dal :: acc else acc in
    match s.al with
    | Some fine when fine >= primo && fine < ultimo -> (fine + 1) :: acc
    | _ -> acc
  ) [primo] spans |> List.sort_uniq compare in
  let rec pairs = function
    | [] -> []
    | [a] -> [a, ultimo]
    | a :: ((b :: _) as rest) -> (a, b - 1) :: pairs rest
  in pairs points

let minimo a spans primo ultimo =
  List.fold_left (fun acc (d, _) -> Int64.min acc (libera a spans d))
    (Int64.of_int a.quantita_totale) (intervalli spans primo ultimo)

let giorni a b =
  if a = b then string_of_int a
  else Printf.sprintf "%d–%d" a b

let carenze catalogo spans righe primo ultimo =
  List.concat_map (fun a ->
    let richieste = Option.value (List.assoc_opt a.id righe) ~default:0 in
    if richieste = 0 then [] else
    List.filter_map (fun (dal, al) ->
      let disponibili = libera a spans dal in
      if Int64.compare disponibili (Int64.of_int richieste) >= 0 then None
      else Some (Printf.sprintf "%s (%s), giorni %s: richieste %d, libere %s, carenza %s."
        a.nome a.id (giorni dal al) richieste (Int64.to_string disponibili)
        (Int64.to_string (Int64.sub (Int64.of_int richieste) disponibili)))
    ) (intervalli spans primo ultimo)
  ) catalogo

let preventivo catalogo righe primo ultimo =
  List.fold_left (fun total (id, q) ->
    let a = List.find (fun a -> a.id = id) catalogo in
    Centesimi.add total (Centesimi.cost q a.tariffa_giornaliera_centesimi primo ultimo)
  ) "0" righe

let maturato catalogo p =
  List.fold_left (fun total r ->
    let a = List.find (fun a -> a.id = r.articolo) catalogo in
    Centesimi.add total (Centesimi.cost r.quantita a.tariffa_giornaliera_centesimi p.inizio r.giorno)
  ) "0" p.rientri

let element tag = Dom_html.document##createElement (Js.string tag)
let append p c = Dom.appendChild p c
let text e s = e##.textContent := Js.some (Js.string s)
let clear e = e##.innerHTML := Js.string ""
let node parent tag s =
  let e = element tag in text e s; append parent e; e
let attr e k v = e##setAttribute (Js.string k) (Js.string v)
let button parent label callback =
  let b = node parent "button" label in
  attr b "type" "button";
  b##.onclick := Dom_html.handler (fun _ -> callback (); Js._false)

let input parent label value numeric changed =
  let wrapper = node parent "label" label in
  let e = element "input" in
  attr e "type" (if numeric then "number" else "text");
  if numeric then (attr e "min" "0"; attr e "step" "1");
  append wrapper e;
  let i = Js.Opt.get (Dom_html.CoerceTo.input e) (fun () -> assert false) in
  i##.value := Js.string value;
  i##.oninput := Dom_html.handler (fun _ -> changed (Js.to_string i##.value); Js._false);
  i

let table parent headers =
  let t = node parent "table" "" in
  let h = node t "thead" "" in
  let r = node h "tr" "" in
  List.iter (fun s -> ignore (node r "th" s)) headers;
  node t "tbody" ""

let mount root catalogo =
  let seen = Hashtbl.create 16 in
  List.iter (fun a ->
    if String.trim a.id = "" || Hashtbl.mem seen a.id then
      fail "Gli identificatori del catalogo devono essere non vuoti e univoci.";
    if a.quantita_totale <= 0 || a.tariffa_giornaliera_centesimi < 0 then
      fail "Quantità totali positive e tariffe non negative richieste.";
    Hashtbl.add seen a.id ()
  ) catalogo;
  let pratiche = ref [] and selezione = ref None and prossimo = ref 1 in
  let moduli = Hashtbl.create 16 in
  let messaggio = ref "" in
  let dal_catalogo = ref "0" and al_catalogo = ref "2" in
  let render_ref = ref (fun () -> ()) in
  let corrente () =
    match !selezione with
    | None -> None
    | Some n -> List.find_opt (fun p -> p.numero = n) !pratiche
  in
  let modulo_di p = Hashtbl.find moduli p.numero in
  let reset_modulo p =
    Hashtbl.replace moduli p.numero {
      cliente_input = p.cliente;
      inizio_input = string_of_int p.inizio;
      fine_input = string_of_int p.fine;
      quantita_input = List.map (fun a -> a.id, ref (string_of_int (richiesta p a.id))) catalogo;
    }
  in
  let nuova () =
    if !prossimo = max_int then fail "Identificatori esauriti.";
    let p = { numero = !prossimo; cliente = ""; inizio = 0; fine = 0;
              righe = []; stato = Bozza; rientri = [] } in
    incr prossimo;
    pratiche := !pratiche @ [p]; selezione := Some p.numero; reset_modulo p;
    messaggio := "Nuova bozza: non occupa disponibilità."
  in
  let leggi m =
    let cliente = String.trim m.cliente_input in
    if cliente = "" then fail "Inserire il cliente.";
    let primo = naturale "Giorno di ritiro" m.inizio_input in
    let ultimo = naturale "Giorno di restituzione previsto" m.fine_input in
    if ultimo < primo then fail "La restituzione prevista precede il ritiro.";
    let righe = List.filter_map (fun (id, v) ->
      let q = naturale ("Quantità " ^ id) !v in
      if q = 0 then None else Some (id, q)) m.quantita_input in
    if righe = [] then fail "Richiedere almeno un'unità.";
    cliente, primo, ultimo, righe
  in
  let applica p (cliente, primo, ultimo, righe) =
    p.cliente <- cliente; p.inizio <- primo; p.fine <- ultimo; p.righe <- righe;
    reset_modulo p
  in
  let act f =
    (try f () with
     | Invalid_argument s | Failure s -> messaggio := "Operazione non applicata: " ^ s);
    (!render_ref) ()
  in
  clear root;
  ignore (node root "h1" "Centro noleggi");
  ignore (node root "p" "Giorni inclusivi dall'apertura. Tutti gli importi sono in centesimi. I dati si perdono ricaricando la pagina.");
  let alert = node root "div" "" in
  attr alert "role" "status"; attr alert "aria-live" "polite";
  let catalog_section = node root "section" "" in
  ignore (node catalog_section "h2" "Catalogo e disponibilità globale");
  let controls = node catalog_section "div" "" in
  let catalog_view = node catalog_section "div" "" in
  let overlaps_view = node catalog_section "div" "" in
  let editor_section = node root "section" "" in
  ignore (node editor_section "h2" "Editor pratica selezionata");
  let toolbar = node editor_section "div" "" in
  button toolbar "Nuova bozza" (fun () -> act nuova);
  let editor = node editor_section "div" "" in
  let list_section = node root "section" "" in
  ignore (node list_section "h2" "Pratiche");
  let list_view = node list_section "div" "" in
  let refresh_catalog () =
    clear catalog_view;
    let interval = try
      let a = naturale "Disponibilità dal giorno" !dal_catalogo in
      let b = naturale "Disponibilità fino al giorno" !al_catalogo in
      if b < a then fail "Intervallo del catalogo invertito.";
      Ok (a, b)
    with Invalid_argument s -> Error s in
    let spans = occupazioni !pratiche None in
    let body = table catalog_view ["ID"; "Attrezzatura"; "Totale"; "Tariffa/giorno (cent)"; "Minimo libero nell'intervallo"] in
    List.iter (fun a ->
      let row = node body "tr" "" in
      let available = match interval with
        | Error _ -> "—"
        | Ok (primo, ultimo) -> Int64.to_string (minimo a spans primo ultimo) in
      List.iter (fun s -> ignore (node row "td" s))
        [a.id; a.nome; string_of_int a.quantita_totale;
         string_of_int a.tariffa_giornaliera_centesimi; available]
    ) catalogo;
    (match interval with Error s -> ignore (node catalog_view "p" s) | Ok _ -> ());
    ignore (node catalog_view "p" "Disponibilità globale: comprende anche la pratica selezionata. Le verifiche di modifica escludono invece la sua occupazione precedente.");
    clear overlaps_view;
    ignore (node overlaps_view "h3" "Sovrapposizioni già presenti (anche oltre l'intervallo visualizzato)");
    let found = ref false in
    let parts = intervalli spans 0 max_int in
    List.iter (fun a -> List.iter (fun (dal, al) ->
      let free = libera a spans dal in
      if Int64.compare free 0L < 0 then begin
        found := true;
        let periodo = if al = max_int then Printf.sprintf "%d–∞" dal else giorni dal al in
        ignore (node overlaps_view "p" (Printf.sprintf "%s (%s), giorni %s: disponibilità %s."
          a.nome a.id periodo (Int64.to_string free)))
      end
    ) parts) catalogo;
    if not !found then ignore (node overlaps_view "p" "Nessuna sovrapposizione.");
    ignore (node overlaps_view "p" "Un'unità ritirata senza restituzione registrata è occupata a tempo indefinito. Le prenotazioni esistenti non vengono cancellate automaticamente.")
  in
  ignore (input controls "Dal giorno " !dal_catalogo true
    (fun s -> dal_catalogo := s; refresh_catalog ()));
  ignore (input controls "Al giorno " !al_catalogo true
    (fun s -> al_catalogo := s; refresh_catalog ()));
  let riassunto_residuo p =
    if p.stato <> Attiva && p.stato <> Chiusa then "0"
    else
      let rows = List.filter_map (fun a ->
        let q = residua p a.id in
        if q = 0 then None else Some (a.id ^ ": " ^ string_of_int q)) catalogo in
      if rows = [] then "0" else String.concat "; " rows
  in
  let refresh_list () =
    clear list_view;
    let body = table list_view ["Selezione"; "Cliente"; "Stato"; "Giorni previsti";
      "Preventivo (cent)"; "Maturato (cent)"; "Ancora in uso"] in
    List.iter (fun p ->
      let row = node body "tr" "" in
      let pick = node row "td" "" in
      let label = (if !selezione = Some p.numero then "▶ " else "") ^ "#" ^ string_of_int p.numero in
      button pick label (fun () -> act (fun () ->
        selezione := Some p.numero; messaggio := "Pratica selezionata."));
      List.iter (fun s -> ignore (node row "td" s))
        [p.cliente; nome_stato p.stato; giorni p.inizio p.fine;
         preventivo catalogo p.righe p.inizio p.fine;
         maturato catalogo p; riassunto_residuo p]
    ) !pratiche
  in
  let render_editor () =
    clear editor;
    match corrente () with
    | None -> ignore (node editor "p" "Selezionare o creare una pratica.")
    | Some p ->
      ignore (node editor "h3" (Printf.sprintf "Pratica #%d — %s" p.numero (nome_stato p.stato)));
      if p.stato = Bozza || p.stato = Confermata then begin
        let m = modulo_di p in
        ignore (node editor "p" "Gli inserimenti rimangono nell'editor anche cambiando selezione. Solo i pulsanti Salva/Conferma/Applica aggiornano la pratica; un errore non cambia le prenotazioni.");
        let fields = node editor "div" "" in
        let quote = node editor "p" "" in
        let update_quote () =
          try
            let _, primo, ultimo, righe = leggi m in
            text quote ("Preventivo dell'editor: " ^ preventivo catalogo righe primo ultimo ^ " cent.")
          with Invalid_argument s -> text quote ("Preventivo non disponibile: " ^ s)
        in
        ignore (input fields "Cliente " m.cliente_input false
          (fun s -> m.cliente_input <- s; update_quote ()));
        ignore (input fields "Giorno di ritiro " m.inizio_input true
          (fun s -> m.inizio_input <- s; update_quote ()));
        ignore (input fields "Giorno di restituzione previsto " m.fine_input true
          (fun s -> m.fine_input <- s; update_quote ()));
        List.iter (fun a ->
          let v = List.assoc a.id m.quantita_input in
          ignore (input fields (a.nome ^ " [" ^ a.id ^ "] quantità ") !v true
            (fun s -> v := s; update_quote ())) catalogo;
        update_quote ();
        if p.stato = Bozza then
          button editor "Salva bozza (senza occupare)" (fun () -> act (fun () ->
            if p.stato <> Bozza then fail "La pratica non è una bozza.";
            let data = leggi (modulo_di p) in
            applica p data; messaggio := "Bozza salvata; nessuna disponibilità occupata."));
        button editor (if p.stato = Bozza then "Conferma bozza" else "Applica modifica")
          (fun () -> act (fun () ->
            if p.stato <> Bozza && p.stato <> Confermata then fail "Pratica non modificabile.";
            let ((_, primo, ultimo, righe) as data) = leggi (modulo_di p) in
            let errors = carenze catalogo (occupazioni !pratiche (Some p.numero)) righe primo ultimo in
            if errors <> [] then fail (String.concat "\n" errors);
            let nuova_conferma = p.stato = Bozza in
            applica p data; p.stato <- Confermata;
            messaggio := if nuova_conferma then "Prenotazione confermata." else "Modifica applicata integralmente."));
        button editor "Scarta inserimenti non applicati" (fun () -> act (fun () ->
          reset_modulo p; messaggio := "Editor ripristinato ai dati salvati."));
        button editor "Annulla pratica" (fun () -> act (fun () ->
          if p.stato <> Bozza && p.stato <> Confermata then fail "Pratica non annullabile dopo il ritiro.";
          p.stato <- Annullata; reset_modulo p; messaggio := "Pratica annullata: disponibilità liberata."));
        if p.stato = Confermata then begin
          ignore (node editor "p" "Il ritiro usa la prenotazione SALVATA, non eventuali modifiche non applicate, e avviene nel suo giorno iniziale.");
          button editor "Registra ritiro della prenotazione salvata" (fun () -> act (fun () ->
            if p.stato <> Confermata then fail "È richiesta una prenotazione confermata.";
            let fisiche = List.filter (fun other -> other.stato = Attiva || other.stato = Chiusa) !pratiche in
            let errors = carenze catalogo (occupazioni fisiche None) p.righe p.inizio p.inizio in
            if errors <> [] then fail ("Ritiro impedito dalle unità fisicamente fuori:\n" ^ String.concat "\n" errors);
            p.stato <- Attiva; reset_modulo p;
            messaggio := "Ritiro registrato nel giorno iniziale. Date e quantità ora sono bloccate."))
        end
      end else begin
        ignore (node editor "p" (Printf.sprintf "%s — giorni previsti %s" p.cliente (giorni p.inizio p.fine)));
        List.iter (fun (id, q) -> ignore (node editor "p" (Printf.sprintf "%s: %d prenotate" id q))) p.righe
      end;
      ignore (node editor "p" ("Preventivo salvato: " ^ preventivo catalogo p.righe p.inizio p.fine ^
        " cent; maturato delle sole unità restituite: " ^ maturato catalogo p ^ " cent; ancora in uso: " ^ riassunto_residuo p ^ "."));
      if p.stato = Attiva then begin
        ignore (node editor "h4" "Registra restituzione parziale");
        let ultimo = List.fold_left (fun n r -> max n r.giorno) p.inizio p.rientri in
        let giorno = ref (string_of_int ultimo) in
        ignore (input editor "Giorno della restituzione " !giorno true (fun s -> giorno := s));
        let values = List.map (fun (id, _) ->
          let v = ref "0" in
          ignore (input editor (Printf.sprintf "%s da restituire (ancora fuori: %d) " id (residua p id))
            !v true (fun s -> v := s));
          id, v) p.righe in
        button editor "Registra restituzione" (fun () -> act (fun () ->
          if p.stato <> Attiva then fail "Noleggio non attivo.";
          let d = naturale "Giorno di restituzione" !giorno in
          let last = List.fold_left (fun n r -> max n r.giorno) p.inizio p.rientri in
          if d < last then fail "Le restituzioni devono essere cronologiche e non precedere il ritiro.";
          let batch = List.filter_map (fun (id, v) ->
            let q = naturale ("Restituzione " ^ id) !v in
            if q > residua p id then fail (id ^ ": restituzione superiore alle unità ancora in uso.");
            if q = 0 then None else Some { articolo = id; quantita = q; giorno = d }) values in
          if batch = [] then fail "Restituire almeno un'unità.";
          p.rientri <- p.rientri @ batch;
          if List.for_all (fun (id, _) -> residua p id = 0) p.righe then p.stato <- Chiusa;
          messaggio := if p.stato = Chiusa then "Ultima restituzione registrata: noleggio chiuso."
            else "Restituzione parziale registrata."))
      end;
      if p.rientri <> [] then begin
        ignore (node editor "h4" "Storico restituzioni");
        let body = table editor ["Giorno"; "Attrezzatura"; "Quantità"; "Importo (cent)"] in
        List.iter (fun r ->
          let a = List.find (fun a -> a.id = r.articolo) catalogo in
          let row = node body "tr" "" in
          List.iter (fun s -> ignore (node row "td" s))
            [string_of_int r.giorno; r.articolo; string_of_int r.quantita;
             Centesimi.cost r.quantita a.tariffa_giornaliera_centesimi p.inizio r.giorno]
        ) p.rientri
      end
  in
  let render () =
    text alert !messaggio;
    refresh_catalog (); refresh_list (); render_editor ()
  in
  render_ref := render;
  nuova ();
  render ()
