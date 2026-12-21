open Js_of_ocaml

type squadra = A | B

type stato = {
  punti_a : int;
  punti_b : int;
  set_a : int;
  set_b : int;
  conclusi : (int * int) list;
  vincitore : squadra option;
}

let iniziale =
  { punti_a = 0; punti_b = 0; set_a = 0; set_b = 0;
    conclusi = []; vincitore = None }

let mount contenitore =
  let document = Dom_html.document in
  contenitore##.textContent := Js.some (Js.string "");
  let elemento tag testo =
    let e = document##createElement (Js.string tag) in
    e##.textContent := Js.some (Js.string testo);
    e
  in
  let aggiungi padre figlio = Dom.appendChild padre figlio in
  let campo etichetta valore =
    let label = elemento "label" (etichetta ^ " ") in
    let input = Dom_html.createInput document in
    input##.value := Js.string valore;
    aggiungi label input;
    aggiungi contenitore label;
    input
  in
  let nome_a = campo "Squadra A:" "Squadra A" in
  let nome_b = campo "Squadra B:" "Squadra B" in
  let pulsante testo =
    let b = Dom_html.createButton document in
    b##.textContent := Js.some (Js.string testo);
    aggiungi contenitore b;
    b
  in
  let avvia = pulsante "Avvia" in
  let punto_a = pulsante "+1 squadra A" in
  let punto_b = pulsante "+1 squadra B" in
  let annulla = pulsante "Annulla ultimo punto" in
  let azzera = pulsante "Azzera" in
  let tabellone = elemento "div" "" in
  tabellone##setAttribute (Js.string "aria-live") (Js.string "polite");
  aggiungi contenitore tabellone;
  let partita = ref iniziale in
  let storia = ref [] in
  let avviata = ref false in
  let nomi = ref ("Squadra A", "Squadra B") in
  let nome input fallback =
    let s = String.trim (Js.to_string input##.value) in
    if s = "" then fallback else s
  in
  let mostra () =
    let s = !partita in
    let a, b = !nomi in
    tabellone##.textContent := Js.some (Js.string "");
    let riga testo = aggiungi tabellone (elemento "p" testo) in
    riga (Printf.sprintf "%s — %s" a b);
    riga (Printf.sprintf "Set vinti: %d — %d" s.set_a s.set_b);
    (match s.vincitore with
     | None ->
         riga (Printf.sprintf "Set corrente: %d; punti: %d — %d"
                 (List.length s.conclusi + 1) s.punti_a s.punti_b)
     | Some squadra ->
         riga ("Vincitore: " ^ (match squadra with A -> a | B -> b)));
    if s.conclusi <> [] then begin
      aggiungi tabellone (elemento "p" "Set conclusi:");
      let elenco = elemento "ol" "" in
      List.iter (fun (pa, pb) ->
        aggiungi elenco (elemento "li" (Printf.sprintf "%d — %d" pa pb))
      ) s.conclusi;
      aggiungi tabellone elenco
    end;
    nome_a##.disabled := Js.bool !avviata;
    nome_b##.disabled := Js.bool !avviata;
    avvia##.disabled := Js.bool !avviata;
    let bloccato = not !avviata || s.vincitore <> None in
    punto_a##.disabled := Js.bool bloccato;
    punto_b##.disabled := Js.bool bloccato;
    annulla##.disabled := Js.bool (!storia = []);
    azzera##.disabled := Js.bool (not !avviata)
  in
  let assegna squadra =
    if !avviata && (!partita).vincitore = None then begin
      let precedente = !partita in
      storia := precedente :: !storia;
      let pa = precedente.punti_a + (if squadra = A then 1 else 0) in
      let pb = precedente.punti_b + (if squadra = B then 1 else 0) in
      let soglia = if List.length precedente.conclusi = 4 then 15 else 25 in
      if max pa pb >= soglia && abs (pa - pb) >= 2 then begin
        let sa = precedente.set_a + (if pa > pb then 1 else 0) in
        let sb = precedente.set_b + (if pb > pa then 1 else 0) in
        let vincitore = if sa = 3 then Some A else if sb = 3 then Some B else None in
        partita := { punti_a = 0; punti_b = 0; set_a = sa; set_b = sb;
                     conclusi = precedente.conclusi @ [pa, pb]; vincitore }
      end else
        partita := { precedente with punti_a = pa; punti_b = pb };
      mostra ()
    end
  in
  avvia##.onclick := Dom_html.handler (fun _ ->
    if not !avviata then begin
      nomi := (nome nome_a "Squadra A", nome nome_b "Squadra B");
      avviata := true;
      mostra ()
    end;
    Js._false);
  punto_a##.onclick := Dom_html.handler (fun _ -> assegna A; Js._false);
  punto_b##.onclick := Dom_html.handler (fun _ -> assegna B; Js._false);
  annulla##.onclick := Dom_html.handler (fun _ ->
    (match !storia with
     | precedente :: resto -> partita := precedente; storia := resto
     | [] -> ());
    mostra ();
    Js._false);
  azzera##.onclick := Dom_html.handler (fun _ ->
    partita := iniziale;
    storia := [];
    avviata := false;
    mostra ();
    Js._false);
  mostra ()
