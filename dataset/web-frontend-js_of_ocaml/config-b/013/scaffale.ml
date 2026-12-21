open Js_of_ocaml

type libro = {
  id : int;
  titolo : string;
  autore : string;
  pagine_totali : int;
  pagine_lette : int;
}

type stato = Da_iniziare | In_lettura | Completato

type voce = { libro : libro; mutable lette : int }

let stato v =
  if v.lette = 0 then Da_iniziare
  else if v.lette = v.libro.pagine_totali then Completato
  else In_lettura

let nome_stato = function
  | Da_iniziare -> "Da iniziare"
  | In_lettura -> "In lettura"
  | Completato -> "Completato"

let percentuale v =
  100. *. float_of_int v.lette /. float_of_int v.libro.pagine_totali

let document = Dom_html.document

let elemento tag : Dom_html.element Js.t =
  Js.Unsafe.meth_call document "createElement" [| Js.Unsafe.inject (Js.string tag) |]

let imposta el nome valore =
  Js.Unsafe.set el nome (Js.string valore)

let valore el =
  Js.to_string (Js.Unsafe.get el "value")

let aggiungi padre figlio = Dom.appendChild padre figlio

let testo el s =
  aggiungi el (document##createTextNode (Js.string s))

let svuota el =
  imposta el "textContent" ""

let ascolta el evento f =
  Js.Unsafe.set el evento (Js.wrap_callback (fun _ -> f ()))

let contiene testo cercato =
  let n = String.length testo and m = String.length cercato in
  let rec cerca i =
    if i + m > n then false
    else if String.sub testo i m = cercato then true
    else cerca (i + 1)
  in
  cerca 0

let minuscolo s =
  let js_string = Js.string s in
  Js.to_string (Js.Unsafe.meth_call js_string "toLowerCase" [||])

let mount root libri =
  let ids = Hashtbl.create (List.length libri) in
  List.iter
    (fun l ->
      if l.pagine_totali <= 0 || l.pagine_lette < 0 || l.pagine_lette > l.pagine_totali then
        invalid_arg "Scaffale.mount: pagine non valide";
      if Hashtbl.mem ids l.id then invalid_arg "Scaffale.mount: identificatore duplicato";
      Hashtbl.add ids l.id ())
    libri;
  let voci = List.map (fun libro -> { libro; lette = libro.pagine_lette }) libri in
  svuota root;
  let controlli = elemento "div" in
  let ricerca = elemento "input" in
  imposta ricerca "type" "search";
  imposta ricerca "placeholder" "Cerca titolo o autore";
  Js.Unsafe.meth_call ricerca "setAttribute"
    [| Js.Unsafe.inject (Js.string "aria-label"); Js.Unsafe.inject (Js.string "Cerca titolo o autore") |]
  |> ignore;
  let filtro = elemento "select" in
  let ordine = elemento "select" in
  let opzione select value label =
    let o = elemento "option" in
    imposta o "value" value;
    testo o label;
    aggiungi select o
  in
  List.iter (fun (v, l) -> opzione filtro v l)
    ["tutti", "Tutti gli stati"; "iniziare", "Da iniziare";
     "lettura", "In lettura"; "completato", "Completato"];
  List.iter (fun (v, l) -> opzione ordine v l)
    ["titolo", "Titolo crescente"; "progresso", "Avanzamento decrescente"];
  let etichetta label controllo =
    let e = elemento "label" in
    testo e (label ^ " ");
    aggiungi e controllo;
    aggiungi controlli e
  in
  etichetta "Ricerca:" ricerca;
  etichetta "Stato:" filtro;
  etichetta "Ordina per:" ordine;
  let riepilogo = elemento "p" in
  let risultati = elemento "div" in
  aggiungi root controlli;
  aggiungi root riepilogo;
  aggiungi root risultati;
  let aggiorna_riepilogo () =
    let iniziare, lettura, completati, pagine =
      List.fold_left
        (fun (a, b, c, p) v ->
          let a, b, c = match stato v with
            | Da_iniziare -> a + 1, b, c
            | In_lettura -> a, b + 1, c
            | Completato -> a, b, c + 1
          in
          a, b, c, Int64.add p (Int64.of_int v.lette))
        (0, 0, 0, 0L) voci
    in
    svuota riepilogo;
    testo riepilogo
      (Printf.sprintf "Intero scaffale — Da iniziare: %d; in lettura: %d; completati: %d; pagine lette: %Ld."
         iniziare lettura completati pagine)
  in
  let rec aggiorna () =
    aggiorna_riepilogo ();
    svuota risultati;
    let q = minuscolo (String.trim (valore ricerca)) in
    let stato_scelto = valore filtro in
    let corrisponde v =
      (contiene (minuscolo v.libro.titolo) q || contiene (minuscolo v.libro.autore) q)
      && (stato_scelto = "tutti" ||
          match stato v, stato_scelto with
          | Da_iniziare, "iniziare" | In_lettura, "lettura" | Completato, "completato" -> true
          | _ -> false)
    in
    let confronta a b =
      let c =
        if valore ordine = "progresso" then
          Float.compare (percentuale b) (percentuale a)
        else String.compare (minuscolo a.libro.titolo) (minuscolo b.libro.titolo)
      in
      if c = 0 then Int.compare a.libro.id b.libro.id else c
    in
    let visibili = List.sort confronta (List.filter corrisponde voci) in
    if visibili = [] then (
      let p = elemento "p" in
      testo p "Nessun libro corrisponde ai filtri.";
      aggiungi risultati p
    ) else (
      let lista = elemento "ul" in
      List.iter
        (fun v ->
          let riga = elemento "li" in
          let descrizione = elemento "span" in
          testo descrizione
            (Printf.sprintf "%s — %s | Totale: %d pagine | Stato: %s | Avanzamento: %.1f%% "
               v.libro.titolo v.libro.autore v.libro.pagine_totali
               (nome_stato (stato v)) (percentuale v));
          aggiungi riga descrizione;
          let label = elemento "label" in
          testo label "Pagine lette: ";
          let input = elemento "input" in
          imposta input "type" "number";
          imposta input "min" "0";
          imposta input "max" (string_of_int v.libro.pagine_totali);
          imposta input "step" "1";
          imposta input "value" (string_of_int v.lette);
          ascolta input "oninput" (fun () ->
            match int_of_string_opt (valore input) with
            | None -> ()
            | Some n ->
                v.lette <- max 0 (min v.libro.pagine_totali n);
                aggiorna ());
          ascolta input "onchange" (fun () ->
            (match int_of_string_opt (valore input) with
             | None -> ()
             | Some n -> v.lette <- max 0 (min v.libro.pagine_totali n));
            aggiorna ());
          aggiungi label input;
          aggiungi riga label;
          aggiungi lista riga)
        visibili;
      aggiungi risultati lista
    )
  in
  ascolta ricerca "oninput" aggiorna;
  ascolta filtro "onchange" aggiorna;
  ascolta ordine "onchange" aggiorna;
  aggiorna ()
