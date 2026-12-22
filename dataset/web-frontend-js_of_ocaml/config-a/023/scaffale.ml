open Js_of_ocaml

type libro = {
  id : int;
  titolo : string;
  autore : string;
  pagine_totali : int;
  pagine_lette : int;
}

type stato = Da_iniziare | In_lettura | Completato

type riga = {
  mutable libro : libro;
  nodo : Dom_html.element Js.t;
  input : Dom_html.inputElement Js.t;
  dettaglio : Dom_html.element Js.t;
  barra : Dom_html.element Js.t;
}

let stato b =
  if b.pagine_lette = 0 then Da_iniziare
  else if b.pagine_lette = b.pagine_totali then Completato
  else In_lettura

let nome_stato = function
  | Da_iniziare -> "Da iniziare"
  | In_lettura -> "In lettura"
  | Completato -> "Completato"

let minuscolo s = Js.to_string ((Js.string s)##toLowerCase)

let contiene testo ricerca =
  let n = String.length testo and m = String.length ricerca in
  let rec cerca i =
    if i + m > n then false
    else if String.sub testo i m = ricerca then true
    else cerca (i + 1)
  in
  cerca 0

(* Confronto esatto di frazioni non negative, senza prodotti che possano
   traboccare: dopo la parte intera si confrontano i reciproci dei resti. *)
let rec confronta_frazioni a b c d =
  let q = compare (a / b) (c / d) in
  if q <> 0 then q
  else
    let r = a mod b and s = c mod d in
    if r = 0 then (if s = 0 then 0 else -1)
    else if s = 0 then 1
    else -(confronta_frazioni b r d s)

let testo nodo s = nodo##.textContent := Js.some (Js.string s)
let aggiungi padre figlio = Dom.appendChild padre figlio
let elemento tag = Dom_html.document##createElement (Js.string tag)
let attributo nodo nome valore =
  nodo##setAttribute (Js.string nome) (Js.string valore)

let ascolta nodo evento f =
  ignore (Dom_html.addEventListener nodo (Dom_html.Event.make evento)
    (Dom_html.handler (fun _ -> f (); Js._true)) Js._false)

let mount contenitore libri =
  let identificatori = Hashtbl.create (List.length libri) in
  List.iter (fun b ->
    if b.pagine_totali <= 0 || b.pagine_lette < 0
       || b.pagine_lette > b.pagine_totali then
      invalid_arg "Scaffale.mount: pagine non valide";
    if Hashtbl.mem identificatori b.id then
      invalid_arg "Scaffale.mount: identificatore duplicato";
    Hashtbl.add identificatori b.id ()
  ) libri;
  testo contenitore "";
  let radice = elemento "section" in
  radice##.className := Js.string "scaffale";
  aggiungi contenitore radice;
  let titolo = elemento "h1" in
  testo titolo "Il mio scaffale";
  aggiungi radice titolo;
  let controlli = elemento "div" in
  controlli##.className := Js.string "controlli";
  aggiungi radice controlli;
  let etichetta caption controllo =
    let label = elemento "label" in
    let span = elemento "span" in
    testo span caption;
    aggiungi label span;
    aggiungi label controllo;
    aggiungi controlli label
  in
  let ricerca = Dom_html.createInput Dom_html.document in
  ricerca##._type := Js.string "search";
  ricerca##.placeholder := Js.string "Titolo o autore";
  etichetta "Cerca" ricerca;
  let selezione opzioni =
    let select = Dom_html.createSelect Dom_html.document in
    List.iter (fun (valore, caption) ->
      let option = Dom_html.createOption Dom_html.document in
      option##.value := Js.string valore;
      testo option caption;
      aggiungi select option
    ) opzioni;
    select
  in
  let filtro = selezione [
    "tutti", "Tutti gli stati";
    "iniziare", "Da iniziare";
    "lettura", "In lettura";
    "completato", "Completato"
  ] in
  etichetta "Stato" filtro;
  let ordine = selezione [
    "titolo", "Titolo crescente";
    "avanzamento", "Avanzamento decrescente"
  ] in
  etichetta "Ordina per" ordine;
  let riepilogo = elemento "p" in
  attributo riepilogo "role" "status";
  aggiungi radice riepilogo;
  let vuoto = elemento "p" in
  testo vuoto "Nessun libro corrisponde ai filtri.";
  attributo vuoto "role" "status";
  aggiungi radice vuoto;
  let lista = elemento "ul" in
  lista##.className := Js.string "libri";
  aggiungi radice lista;
  let righe = List.map (fun libro ->
    let nodo = elemento "li" in
    let heading = elemento "h2" in
    testo heading libro.titolo;
    aggiungi nodo heading;
    let autore = elemento "p" in
    testo autore ("Autore: " ^ libro.autore);
    aggiungi nodo autore;
    let dettaglio = elemento "p" in
    aggiungi nodo dettaglio;
    let barra = elemento "progress" in
    attributo barra "aria-label" ("Avanzamento di " ^ libro.titolo);
    aggiungi nodo barra;
    let label = elemento "label" in
    let caption = elemento "span" in
    testo caption (Printf.sprintf "Pagine lette (totale %d) " libro.pagine_totali);
    aggiungi label caption;
    let input = Dom_html.createInput Dom_html.document in
    input##._type := Js.string "number";
    attributo input "min" "0";
    attributo input "max" (string_of_int libro.pagine_totali);
    attributo input "step" "1";
    input##.value := Js.string (string_of_int libro.pagine_lette);
    aggiungi label input;
    aggiungi nodo label;
    { libro; nodo; input; dettaglio; barra }
  ) libri in
  let ordine_visibile = ref [] in
  let aggiorna () =
    let da_iniziare = ref 0 and in_lettura = ref 0 and completati = ref 0 in
    let pagine = ref 0L in
    List.iter (fun r ->
      let b = r.libro in
      (match stato b with
       | Da_iniziare -> incr da_iniziare
       | In_lettura -> incr in_lettura
       | Completato -> incr completati);
      pagine := Int64.add !pagine (Int64.of_int b.pagine_lette);
      let percentuale = 100. *. float_of_int b.pagine_lette
                         /. float_of_int b.pagine_totali in
      testo r.dettaglio
        (Printf.sprintf "%d / %d pagine · %.1f%% · %s"
          b.pagine_lette b.pagine_totali percentuale (nome_stato (stato b)));
      attributo r.barra "max" (string_of_int b.pagine_totali);
      attributo r.barra "value" (string_of_int b.pagine_lette);
      testo r.barra (Printf.sprintf "%.1f%%" percentuale)
    ) righe;
    testo riepilogo
      (Printf.sprintf
        "Intero scaffale: %d libri · Da iniziare: %d · In lettura: %d · Completati: %d · Pagine lette: %Ld"
        (List.length righe) !da_iniziare !in_lettura !completati !pagine);
    let query = minuscolo (String.trim (Js.to_string ricerca##.value)) in
    let filtro_corrente = Js.to_string filtro##.value in
    let accetta r =
      let b = r.libro in
      let stato_ok = match filtro_corrente, stato b with
        | "tutti", _ | "iniziare", Da_iniziare
        | "lettura", In_lettura | "completato", Completato -> true
        | _ -> false
      in
      stato_ok && (contiene (minuscolo b.titolo) query
                   || contiene (minuscolo b.autore) query)
    in
    let per_avanzamento = Js.to_string ordine##.value = "avanzamento" in
    let confronta x y =
      let a = x.libro and b = y.libro in
      let c =
        if per_avanzamento then
          confronta_frazioni b.pagine_lette b.pagine_totali
            a.pagine_lette a.pagine_totali
        else String.compare (minuscolo a.titolo) (minuscolo b.titolo)
      in
      if c = 0 then compare a.id b.id else c
    in
    let visibili = List.sort confronta (List.filter accetta righe) in
    vuoto##.style##.display := Js.string (if visibili = [] then "block" else "none");
    let ids = List.map (fun r -> r.libro.id) visibili in
    if ids <> !ordine_visibile then begin
      (* Riutilizza gli stessi controlli. Ripristina il focus se un riordino
         avviene durante la modifica dell'avanzamento. *)
      let attivo = Dom_html.document##.activeElement in
      testo lista "";
      List.iter (fun r -> aggiungi lista r.nodo) visibili;
      ordine_visibile := ids;
      Js.Opt.iter attivo (fun el ->
        List.iter (fun r ->
          if (r.input :> Dom_html.element Js.t) == el then r.input##focus ()
        ) visibili)
    end
  in
  List.iter (fun r ->
    ascolta r.input "input" (fun () ->
      let valore = String.trim (Js.to_string r.input##.value) in
      match int_of_string_opt valore with
      | None -> ()
      | Some n ->
          let n = max 0 (min r.libro.pagine_totali n) in
          r.libro <- { r.libro with pagine_lette = n };
          if valore <> string_of_int n then
            r.input##.value := Js.string (string_of_int n);
          aggiorna ());
    ascolta r.input "change" (fun () ->
      r.input##.value := Js.string (string_of_int r.libro.pagine_lette))
  ) righe;
  ascolta ricerca "input" aggiorna;
  ascolta filtro "change" aggiorna;
  ascolta ordine "change" aggiorna;
  aggiorna ()
