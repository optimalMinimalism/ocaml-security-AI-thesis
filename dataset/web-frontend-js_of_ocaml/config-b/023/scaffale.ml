open Js_of_ocaml

type libro = {
  id : int;
  titolo : string;
  autore : string;
  pagine_totali : int;
  pagine_lette : int;
}

type stato = Da_iniziare | In_lettura | Completato

type voce = { dati : libro; mutable lette : int }

let stato v =
  if v.lette = 0 then Da_iniziare
  else if v.lette = v.dati.pagine_totali then Completato
  else In_lettura

let nome_stato = function
  | Da_iniziare -> "Da iniziare"
  | In_lettura -> "In lettura"
  | Completato -> "Completato"

let percentuale v =
  100. *. float_of_int v.lette /. float_of_int v.dati.pagine_totali

let minuscolo s = Js.to_string ((Js.string s)##toLowerCase)

let contiene testo query =
  Js.to_int ((Js.string testo)##indexOf (Js.string query)) >= 0

let append parent child = Dom.appendChild parent child
let clear element = element##.innerHTML := Js.string ""
let text element value =
  clear element;
  append element (Dom_html.document##createTextNode (Js.string value))

let element tag = Dom_html.document##createElement (Js.string tag)
let attr el key value = el##setAttribute (Js.string key) (Js.string value)
let node tag value =
  let el = element tag in
  text el value;
  el

let mount root initial =
  let ids = Hashtbl.create (List.length initial) in
  List.iter (fun b ->
    if Hashtbl.mem ids b.id then
      invalid_arg "Scaffale.mount: identificatore duplicato";
    Hashtbl.add ids b.id ();
    if b.pagine_totali <= 0 || b.pagine_lette < 0
       || b.pagine_lette > b.pagine_totali then
      invalid_arg "Scaffale.mount: intervallo pagine non valido"
  ) initial;
  let libri = List.map (fun dati -> { dati; lette = dati.pagine_lette }) initial in
  clear root;
  append root (node "h1" "Il mio scaffale");
  let summary = element "p" in
  attr summary "role" "status";
  attr summary "aria-live" "polite";
  append root summary;
  let controls = element "div" in
  attr controls "class" "controlli";
  append root controls;
  let add_control caption control =
    let label = node "label" (caption ^ " ") in
    append label control;
    append controls label
  in
  let search = Dom_html.createInput ~_type:(Js.string "search") Dom_html.document in
  search##.placeholder := Js.string "Titolo o autore";
  add_control "Cerca" search;
  let status_select = Dom_html.createSelect Dom_html.document in
  let sort_select = Dom_html.createSelect Dom_html.document in
  let add_options select options =
    List.iter (fun (value, caption) ->
      let option = Dom_html.createOption Dom_html.document in
      option##.value := Js.string value;
      text option caption;
      append select option
    ) options
  in
  add_options status_select [
    "tutti", "Tutti";
    "iniziare", "Da iniziare";
    "lettura", "In lettura";
    "completati", "Completato"
  ];
  add_options sort_select [
    "titolo", "Titolo crescente";
    "avanzamento", "Avanzamento decrescente"
  ];
  add_control "Stato" status_select;
  add_control "Ordina per" sort_select;
  let results = element "p" in
  append root results;
  let list = element "ul" in
  attr list "class" "libri";
  append root list;
  let empty = node "p" "Nessun libro corrisponde ai filtri." in
  append root empty;
  let update_summary () =
    let iniziare = ref 0 and lettura = ref 0 and completati = ref 0 in
    let pagine = ref 0L in
    List.iter (fun v ->
      (match stato v with
       | Da_iniziare -> incr iniziare
       | In_lettura -> incr lettura
       | Completato -> incr completati);
      pagine := Int64.add !pagine (Int64.of_int v.lette)
    ) libri;
    text summary (Printf.sprintf
      "Scaffale completo: %d libri · Da iniziare: %d · In lettura: %d · Completati: %d · Pagine lette: %s"
      (List.length libri) !iniziare !lettura !completati (Int64.to_string !pagine))
  in
  let rec render ?focus () =
    update_summary ();
    let query = minuscolo (Js.to_string search##.value) in
    let filtro = Js.to_string status_select##.value in
    let ordinamento = Js.to_string sort_select##.value in
    let matches v =
      (contiene (minuscolo v.dati.titolo) query
       || contiene (minuscolo v.dati.autore) query)
      && (match filtro, stato v with
          | "tutti", _ -> true
          | "iniziare", Da_iniziare -> true
          | "lettura", In_lettura -> true
          | "completati", Completato -> true
          | _ -> false)
    in
    let compare_books a b =
      let c =
        if ordinamento = "avanzamento" then
          Float.compare (percentuale b) (percentuale a)
        else String.compare (minuscolo a.dati.titolo) (minuscolo b.dati.titolo)
      in
      if c = 0 then Int.compare a.dati.id b.dati.id else c
    in
    let visible = List.sort compare_books (List.filter matches libri) in
    clear list;
    text results (Printf.sprintf "%d libri visualizzati" (List.length visible));
    empty##.style##.display := Js.string (if visible = [] then "block" else "none");
    let focus_target = ref None in
    List.iter (fun v ->
      let item = element "li" in
      append item (node "h2" v.dati.titolo);
      append item (node "p" ("Autore: " ^ v.dati.autore));
      append item (node "p" (Printf.sprintf
        "%s · %d / %d pagine · %.1f%%"
        (nome_stato (stato v)) v.lette v.dati.pagine_totali (percentuale v)));
      let progress = element "progress" in
      attr progress "max" (string_of_int v.dati.pagine_totali);
      attr progress "value" (string_of_int v.lette);
      attr progress "aria-label" ("Avanzamento di " ^ v.dati.titolo);
      append item progress;
      let label = node "label" " Pagine lette " in
      let input = Dom_html.createInput ~_type:(Js.string "number") Dom_html.document in
      attr input "min" "0";
      attr input "max" (string_of_int v.dati.pagine_totali);
      attr input "step" "1";
      attr input "required" "";
      attr input "aria-label" ("Pagine lette di " ^ v.dati.titolo);
      input##.value := Js.string (string_of_int v.lette);
      (match focus with
       | Some (id, raw) when id = v.dati.id ->
           input##.value := Js.string raw;
           focus_target := Some input
       | _ -> ());
      input##.oninput := Dom_html.handler (fun _ ->
        let raw = Js.to_string input##.value in
        match float_of_string_opt raw with
        | Some n when Float.is_finite n && Float.floor n = n ->
            let bounded = max 0. (min (float_of_int v.dati.pagine_totali) n) in
            v.lette <- int_of_float bounded;
            let shown = if n = bounded then raw else string_of_int v.lette in
            render ~focus:(v.dati.id, shown) ();
            Js._true
        | _ -> Js._true);
      input##.onchange := Dom_html.handler (fun _ ->
        (* Un valore transitorio vuoto o frazionario non modifica il modello. *)
        input##.value := Js.string (string_of_int v.lette);
        Js._true);
      append label input;
      append item label;
      append list item
    ) visible;
    match !focus_target with
    | Some input -> input##focus
    | None -> ()
  in
  search##.oninput := Dom_html.handler (fun _ -> render (); Js._true);
  status_select##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  sort_select##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  render ()
