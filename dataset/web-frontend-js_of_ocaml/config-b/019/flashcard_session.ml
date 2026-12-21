open Js_of_ocaml

type card = {
  id : string;
  category : string;
  question : string;
  answer : string;
}

type entry = {
  card : card;
  mutable presentations : int;
}

type session = {
  entries : entry list;
  mutable round : entry list;
  mutable remaining : entry list;
  mutable repeat_rev : entry list;
  mutable round_number : int;
  mutable position : int;
  mutable revealed : bool;
}

let document = Dom_html.document

let clear element =
  element##.textContent := Js.some (Js.string "")

let append_text parent tag text =
  let element = Dom_html.createElement document (Js.string tag) in
  element##.textContent := Js.some (Js.string text);
  Dom.appendChild parent element;
  element

let button parent label action =
  let element = Dom_html.createButton document in
  element##.textContent := Js.some (Js.string label);
  element##.onclick := Dom_html.handler (fun _ -> action (); Js._false);
  Dom.appendChild parent element;
  element

let categories cards =
  List.fold_left
    (fun acc card ->
      if List.mem card.category acc then acc else acc @ [card.category])
    [] cards

let mount root cards =
  let selected = ref (categories cards) in
  let session = ref None in
  let rec selection message =
    session := None;
    clear root;
    ignore (append_text root "h1" "Ripasso di botanica");
    ignore (append_text root "p" "Scegli le categorie per iniziare.");
    let choices = Dom_html.createDiv document in
    Dom.appendChild root choices;
    List.iter
      (fun category ->
        let label = Dom_html.createLabel document in
        let checkbox = Dom_html.createInput ~_type:(Js.string "checkbox") document in
        checkbox##.checked := Js.bool (List.mem category !selected);
        checkbox##.onchange := Dom_html.handler (fun _ ->
          if Js.to_bool checkbox##.checked then
            selected := category :: List.filter ((<>) category) !selected
          else selected := List.filter ((<>) category) !selected;
          Js._true);
        Dom.appendChild label checkbox;
        Dom.appendChild label (document##createTextNode (Js.string (" " ^ category)));
        Dom.appendChild choices label;
        Dom.appendChild choices (Dom_html.createBr document))
      (categories cards);
    (match message with
     | None -> ()
     | Some text -> ignore (append_text root "p" text));
    ignore (button root "Inizia sessione" (fun () ->
      let chosen = List.filter (fun card -> List.mem card.category !selected) cards in
      match chosen with
      | [] -> selection (Some "Nessuna carta nelle categorie selezionate.")
      | _ ->
          let entries = List.map (fun card -> { card; presentations = 0 }) chosen in
          let state = {
            entries; round = entries; remaining = entries; repeat_rev = [];
            round_number = 1; position = 1; revealed = false;
          } in
          session := Some state;
          show_current state))
  and show_current state =
    match state.remaining with
    | [] -> summary state
    | entry :: _ ->
        entry.presentations <- entry.presentations + 1;
        render_card state entry
  and render_card state entry =
    clear root;
    ignore (append_text root "h1" "Ripasso di botanica");
    ignore (append_text root "p"
      (Printf.sprintf "Giro %d · Carta %d di %d" state.round_number state.position
        (List.length state.round)));
    ignore (append_text root "p" ("Categoria: " ^ entry.card.category));
    ignore (append_text root "h2" entry.card.question);
    if state.revealed then begin
      ignore (append_text root "p" entry.card.answer);
      ignore (button root "Ricordata" (fun () -> rate state false));
      ignore (button root "Da ripetere" (fun () -> rate state true))
    end else
      ignore (button root "Rivela risposta" (fun () ->
        state.revealed <- true;
        render_card state entry))
  and rate state repeat =
    match state.remaining with
    | [] -> ()
    | entry :: rest ->
        if repeat then state.repeat_rev <- entry :: state.repeat_rev;
        state.remaining <- rest;
        state.revealed <- false;
        if rest <> [] then begin
          state.position <- state.position + 1;
          show_current state
        end else begin
          let next = List.rev state.repeat_rev in
          state.repeat_rev <- [];
          match next with
          | [] -> summary state
          | _ ->
              state.round <- next;
              state.remaining <- next;
              state.round_number <- state.round_number + 1;
              state.position <- 1;
              show_current state
        end
  and summary state =
    clear root;
    ignore (append_text root "h1" "Sessione completata");
    ignore (append_text root "p" "Risultati per carta:");
    let list = Dom_html.createUl document in
    Dom.appendChild root list;
    List.iter (fun entry ->
      ignore (append_text list "li"
        (Printf.sprintf "%s — %s: %d presentazioni, %d ripetizioni"
          entry.card.id entry.card.question entry.presentations
          (max 0 (entry.presentations - 1))))) state.entries;
    ignore (button root "Nuova sessione" (fun () -> selection None))
  in
  selection None
