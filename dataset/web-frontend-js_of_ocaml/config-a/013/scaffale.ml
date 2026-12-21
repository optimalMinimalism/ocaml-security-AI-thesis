open Js_of_ocaml

type libro = {
  id : int;
  titolo : string;
  autore : string;
  pagine_totali : int;
  pagine_lette : int;
}

type stato = Da_iniziare | In_lettura | Completato

let stato libro =
  if libro.pagine_lette = 0 then Da_iniziare
  else if libro.pagine_lette = libro.pagine_totali then Completato
  else In_lettura

let nome_stato = function
  | Da_iniziare -> "Da iniziare"
  | In_lettura -> "In lettura"
  | Completato -> "Completato"

let percentuale libro =
  100. *. float_of_int libro.pagine_lette /. float_of_int libro.pagine_totali

let mount root libri_iniziali =
  let ids = Hashtbl.create (List.length libri_iniziali) in
  List.iter (fun libro ->
    if libro.pagine_totali <= 0 || libro.pagine_lette < 0 ||
       libro.pagine_lette > libro.pagine_totali || Hashtbl.mem ids libro.id
    then invalid_arg "Scaffale.mount: libro non valido o identificatore duplicato";
    Hashtbl.add ids libro.id ()) libri_iniziali;
  let libri = ref libri_iniziali in
  let document = Dom_html.document in
  let text s = document##createTextNode (Js.string s) in
  let append parent child = Dom.appendChild parent child in
  let clear element = element##.textContent := Js.some (Js.string "") in
  let div () = Dom_html.createDiv document in
  let label caption control =
    let l = Dom_html.createLabel document in
    append l (text (caption ^ " "));
    append l control;
    l
  in
  let option select value caption =
    let o = Dom_html.createOption document in
    o##.value := Js.string value;
    o##.textContent := Js.some (Js.string caption);
    append select o
  in
  clear root;
  let controls = div () in
  let search = Dom_html.createInput ~_type:(Js.string "search") document in
  let status = Dom_html.createSelect document in
  let order = Dom_html.createSelect document in
  option status "tutti" "Tutti";
  option status "iniziare" "Da iniziare";
  option status "lettura" "In lettura";
  option status "completato" "Completato";
  option order "titolo" "Titolo";
  option order "avanzamento" "Avanzamento";
  append controls (label "Cerca titolo o autore" search);
  append controls (label "Stato" status);
  append controls (label "Ordina per" order);
  let summary = div () in
  let results = div () in
  append root controls;
  append root summary;
  append root results;
  let lower s = Js.to_string (Js.string s)##toLowerCase in
  let contains haystack needle =
    let n = String.length needle and h = String.length haystack in
    let rec loop i =
      i + n <= h && (String.sub haystack i n = needle || loop (i + 1))
    in
    loop 0
  in
  let rec render () =
    let da_iniziare, in_lettura, completati, pagine =
      List.fold_left (fun (a, b, c, p) libro ->
        let p = p + libro.pagine_lette in
        match stato libro with
        | Da_iniziare -> (a + 1, b, c, p)
        | In_lettura -> (a, b + 1, c, p)
        | Completato -> (a, b, c + 1, p)
      ) (0, 0, 0, 0) !libri
    in
    summary##.textContent := Js.some (Js.string (Printf.sprintf
      "Da iniziare: %d | In lettura: %d | Completati: %d | Pagine lette: %d"
      da_iniziare in_lettura completati pagine));
    let query = lower (Js.to_string search##.value) in
    let selected = Js.to_string status##.value in
    let visible = List.filter (fun libro ->
      (contains (lower libro.titolo) query || contains (lower libro.autore) query)
      && (selected = "tutti" ||
          match selected, stato libro with
          | "iniziare", Da_iniziare | "lettura", In_lettura
          | "completato", Completato -> true
          | _ -> false)
    ) !libri in
    let compare_libri a b =
      let primary =
        if Js.to_string order##.value = "avanzamento" then
          Float.compare (percentuale b) (percentuale a)
        else String.compare (lower a.titolo) (lower b.titolo)
      in
      if primary = 0 then Int.compare a.id b.id else primary
    in
    let visible = List.sort compare_libri visible in
    clear results;
    if visible = [] then append results (text "Nessun libro corrisponde ai filtri.")
    else List.iter (fun libro ->
      let card = div () in
      let heading = Dom_html.createH3 document in
      append heading (text (libro.titolo ^ " — " ^ libro.autore));
      append card heading;
      let details = div () in
      append details (text (Printf.sprintf "%d / %d pagine · %s · %.1f%%"
        libro.pagine_lette libro.pagine_totali (nome_stato (stato libro))
        (percentuale libro)));
      append card details;
      let input = Dom_html.createInput ~_type:(Js.string "number") document in
      input##.min := Js.string "0";
      input##.max := Js.string (string_of_int libro.pagine_totali);
      input##.step := Js.string "1";
      input##.value := Js.string (string_of_int libro.pagine_lette);
      input##.oninput := Dom_html.handler (fun _ ->
        let raw = Js.to_string input##.value in
        (match int_of_string_opt raw with
         | None -> ()
         | Some value ->
           let value = max 0 (min libro.pagine_totali value) in
           libri := List.map (fun b ->
             if b.id = libro.id then { b with pagine_lette = value } else b
           ) !libri;
           render ());
        Js._true);
      input##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
      append card (label "Pagine lette" input);
      append results card
    ) visible
  in
  search##.oninput := Dom_html.handler (fun _ -> render (); Js._true);
  status##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  order##.onchange := Dom_html.handler (fun _ -> render (); Js._true);
  render ()
