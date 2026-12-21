open Js_of_ocaml

type card = {
  id : string;
  category : string;
  question : string;
  answer : string;
}

type entry = { card : card; mutable presentations : int }

let mount root cards =
  let document = Dom_html.document in
  let make tag = document##createElement (Js.string tag) in
  let text element value = element##.textContent := Js.some (Js.string value) in
  let append parent child = Dom.appendChild parent child in
  let clear () =
    let rec loop () =
      match Js.Opt.to_option root##.firstChild with
      | None -> ()
      | Some node -> Dom.removeChild root node; loop ()
    in
    loop ()
  in
  let add_text parent tag value =
    let element = make tag in
    text element value;
    append parent element;
    element
  in
  let button parent label action =
    let element = Dom_html.createButton document in
    element##.type_ := Js.string "button";
    text element label;
    element##.onclick := Dom_html.handler (fun _ -> action (); Js._false);
    append parent element;
    element
  in
  let categories =
    List.fold_left
      (fun acc card -> if List.mem card.category acc then acc else acc @ [card.category])
      [] cards
  in
  let rec selection message =
    clear ();
    ignore (add_text root "h1" "Ripasso di botanica");
    ignore (add_text root "p" "Scegli le categorie per iniziare.");
    let choices =
      List.map
        (fun category ->
          let label = make "label" in
          let checkbox = Dom_html.createInput ~_type:(Js.string "checkbox") document in
          checkbox##.checked := Js._true;
          append label checkbox;
          ignore (add_text label "span" (" " ^ category));
          append root label;
          ignore (add_text root "br" "");
          (category, checkbox))
        categories
    in
    (match message with
     | None -> ()
     | Some value -> let p = add_text root "p" value in p##setAttribute (Js.string "role") (Js.string "alert"));
    ignore (button root "Avvia sessione" (fun () ->
      let selected =
        List.filter_map (fun (category, checkbox) ->
          if Js.to_bool checkbox##.checked then Some category else None) choices
      in
      let entries =
        List.filter_map (fun card ->
          if List.mem card.category selected then Some { card; presentations = 0 } else None) cards
      in
      match entries with
      | [] -> selection (Some "Nessuna carta nelle categorie selezionate. Scegli almeno una categoria contenente carte.")
      | _ -> show_card entries 1 entries 1 []))
  and show_card all round remaining position repeat_rev =
    match remaining with
    | [] -> assert false
    | entry :: tail ->
      entry.presentations <- entry.presentations + 1;
      clear ();
      ignore (add_text root "h1" "Ripasso di botanica");
      let round_total = position + List.length tail in
      ignore (add_text root "p" (Printf.sprintf "Giro %d · Carta %d di %d" round position round_total));
      ignore (add_text root "p" ("Categoria: " ^ entry.card.category));
      ignore (add_text root "h2" entry.card.question);
      let answer = add_text root "p" "" in
      let controls = make "div" in
      let advance remembered =
        let repeat_rev = if remembered then repeat_rev else entry :: repeat_rev in
        match tail with
        | _ :: _ -> show_card all round tail (position + 1) repeat_rev
        | [] ->
          match List.rev repeat_rev with
          | [] -> summary all
          | next -> show_card all (round + 1) next 1 []
      in
      let reveal = button root "Mostra risposta" (fun () -> ()) in
      let remembered = button controls "Ricordata" (fun () -> advance true) in
      let forgotten = button controls "Da ripetere" (fun () -> advance false) in
      remembered##.disabled := Js._true;
      forgotten##.disabled := Js._true;
      reveal##.onclick := Dom_html.handler (fun _ ->
        text answer entry.card.answer;
        reveal##.disabled := Js._true;
        remembered##.disabled := Js._false;
        forgotten##.disabled := Js._false;
        Js._false);
      append root controls
  and summary entries =
    clear ();
    ignore (add_text root "h1" "Sessione completata");
    ignore (add_text root "p" "Risultati per carta:");
    let list = make "ul" in
    List.iter (fun entry ->
      ignore (add_text list "li"
        (Printf.sprintf "%s — %s: %d presentazioni, %d ripetizioni"
           entry.card.id entry.card.question entry.presentations (entry.presentations - 1)))) entries;
    append root list;
    ignore (button root "Nuova sessione" (fun () -> selection None))
  in
  selection None
