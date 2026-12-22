open Js_of_ocaml

type squadra = A | B

type stato = {
  avviato : bool;
  punti_a : int;
  punti_b : int;
  set_a : int;
  set_b : int;
  conclusi : (int * int) list;
  vincitore : squadra option;
}

let iniziale = {
  avviato = false;
  punti_a = 0;
  punti_b = 0;
  set_a = 0;
  set_b = 0;
  conclusi = [];
  vincitore = None;
}

let assegna stato squadra =
  let a = stato.punti_a + (if squadra = A then 1 else 0) in
  let b = stato.punti_b + (if squadra = B then 1 else 0) in
  let soglia = if List.length stato.conclusi = 4 then 15 else 25 in
  if max a b >= soglia && abs (a - b) >= 2 then
    let set_a = stato.set_a + (if a > b then 1 else 0) in
    let set_b = stato.set_b + (if b > a then 1 else 0) in
    let vincitore =
      if set_a = 3 then Some A
      else if set_b = 3 then Some B
      else None
    in
    {
      avviato = true;
      punti_a = (if vincitore = None then 0 else a);
      punti_b = (if vincitore = None then 0 else b);
      set_a;
      set_b;
      conclusi = stato.conclusi @ [a, b];
      vincitore;
    }
  else { stato with punti_a = a; punti_b = b }

let mount contenitore =
  let documento = Dom_html.document in
  let stato = ref iniziale in
  let cronologia = ref [] in
  let nome_a = ref "Squadra A" in
  let nome_b = ref "Squadra B" in
  let append padre figlio = Dom.appendChild padre figlio in
  let testo padre valore =
    append padre (documento##createTextNode (Js.string valore))
  in
  let elemento tag = documento##createElement (Js.string tag) in
  let paragrafo padre valore =
    let p = elemento "p" in
    testo p valore;
    append padre p
  in
  let nome = function A -> !nome_a | B -> !nome_b in
  let normalizza fallback valore =
    match String.trim valore with "" -> fallback | s -> s
  in
  let rec render () =
    contenitore##.innerHTML := Js.string "";
    let s = !stato in
    let titolo = elemento "h1" in
    testo titolo "Segnapunti pallavolo";
    append contenitore titolo;

    let configurazione = elemento "div" in
    let campo etichetta riferimento =
      let label = elemento "label" in
      testo label (etichetta ^ " ");
      let input = Dom_html.createInput documento in
      input##.value := Js.string !riferimento;
      input##.disabled := Js.bool s.avviato;
      input##setAttribute (Js.string "type") (Js.string "text");
      ignore (Dom_html.addEventListener input
        (Dom_html.Event.make "input")
        (Dom_html.handler (fun _ ->
          riferimento := Js.to_string input##.value;
          Js._true)) Js._false);
      append label input;
      append configurazione label;
      input
    in
    let input_a = campo "Nome squadra A" nome_a in
    let input_b = campo "Nome squadra B" nome_b in
    append contenitore configurazione;

    let comandi = elemento "div" in
    let pulsante etichetta disabilitato azione =
      let button = Dom_html.createButton documento in
      button##setAttribute (Js.string "type") (Js.string "button");
      button##.disabled := Js.bool disabilitato;
      testo button etichetta;
      button##.onclick := Dom_html.handler (fun _ ->
        azione ();
        Js._false);
      append comandi button
    in
    pulsante "Avvia incontro" s.avviato (fun () ->
      if not (!stato).avviato then begin
        nome_a := normalizza "Squadra A" (Js.to_string input_a##.value);
        nome_b := normalizza "Squadra B" (Js.to_string input_b##.value);
        stato := { iniziale with avviato = true };
        cronologia := [];
        render ()
      end);
    let punto squadra () =
      let precedente = !stato in
      if precedente.avviato && precedente.vincitore = None then begin
        cronologia := precedente :: !cronologia;
        stato := assegna precedente squadra;
        render ()
      end
    in
    let punti_disabilitati = not s.avviato || s.vincitore <> None in
    pulsante ("+1 " ^ !nome_a) punti_disabilitati (punto A);
    pulsante ("+1 " ^ !nome_b) punti_disabilitati (punto B);
    pulsante "Annulla ultimo punto" (!cronologia = []) (fun () ->
      match !cronologia with
      | [] -> ()
      | precedente :: resto ->
          stato := precedente;
          cronologia := resto;
          render ());
    pulsante "Azzera incontro" false (fun () ->
      nome_a := Js.to_string input_a##.value;
      nome_b := Js.to_string input_b##.value;
      stato := iniziale;
      cronologia := [];
      render ());
    append contenitore comandi;

    let tabellone = elemento "section" in
    tabellone##setAttribute (Js.string "aria-live") (Js.string "polite");
    tabellone##setAttribute (Js.string "aria-atomic") (Js.string "true");
    if not s.avviato then
      paragrafo tabellone "Incontro non avviato. Imposta i nomi e premi Avvia incontro."
    else begin
      let numero_set =
        List.length s.conclusi + (if s.vincitore = None then 1 else 0)
      in
      paragrafo tabellone
        (Printf.sprintf "Set %d di massimo 5 — soglia %d, vantaggio minimo 2"
           numero_set (if numero_set = 5 then 15 else 25));
      paragrafo tabellone
        (Printf.sprintf "%s: %d punti — %d set vinti"
           !nome_a s.punti_a s.set_a);
      paragrafo tabellone
        (Printf.sprintf "%s: %d punti — %d set vinti"
           !nome_b s.punti_b s.set_b);
      match s.vincitore with
      | None -> paragrafo tabellone "Incontro in corso."
      | Some squadra ->
          paragrafo tabellone ("Vincitore finale: " ^ nome squadra)
    end;
    let sottotitolo = elemento "h2" in
    testo sottotitolo "Set conclusi";
    append tabellone sottotitolo;
    if s.conclusi = [] then paragrafo tabellone "Nessun set concluso."
    else begin
      let elenco = elemento "ol" in
      List.iteri (fun indice (a, b) ->
        let voce = elemento "li" in
        testo voce
          (Printf.sprintf "Set %d: %s %d – %d %s; vince %s"
             (indice + 1) !nome_a a b !nome_b
             (nome (if a > b then A else B)));
        append elenco voce
      ) s.conclusi;
      append tabellone elenco
    end;
    append contenitore tabellone
  in
  render ()
