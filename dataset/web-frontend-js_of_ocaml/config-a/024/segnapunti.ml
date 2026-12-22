open Js_of_ocaml

type state = {
  started : bool;
  points_a : int;
  points_b : int;
  completed : (int * int) list;
}

let initial = {
  started = false;
  points_a = 0;
  points_b = 0;
  completed = [];
}

let sets_won completed =
  List.fold_left
    (fun (a, b) (pa, pb) ->
      if pa > pb then (a + 1, b) else (a, b + 1))
    (0, 0) completed

let winner state =
  let a, b = sets_won state.completed in
  if a >= 3 then Some true
  else if b >= 3 then Some false
  else None

let mount container =
  let document = Dom_html.document in
  let element tag = document##createElement (Js.string tag) in
  let set_text node value =
    node##.textContent := Js.some (Js.string value)
  in
  let append parent child = Dom.appendChild parent child in
  let paragraph parent value =
    let p = element "p" in
    set_text p value;
    append parent p;
    p
  in
  let button parent label action =
    let b = Dom_html.createButton document in
    b##.type_ := Js.string "button";
    b##setAttribute (Js.string "data-action") (Js.string action);
    set_text b label;
    append parent b;
    b
  in
  container##.innerHTML := Js.string "";
  let section = element "section" in
  section##setAttribute (Js.string "aria-label") (Js.string "Segnapunti pallavolo");
  append container section;
  let heading = element "h1" in
  set_text heading "Segnapunti pallavolo";
  append section heading;
  let names = element "div" in
  append section names;
  let name_input label_text default =
    let label = element "label" in
    set_text label (label_text ^ " ");
    let input = Dom_html.createInput document in
    input##.type_ := Js.string "text";
    input##.value := Js.string default;
    input##.maxLength := 80;
    append label input;
    append names label;
    input
  in
  let input_a = name_input "Prima squadra" "Squadra A" in
  let input_b = name_input "Seconda squadra" "Squadra B" in
  let commands = element "div" in
  append section commands;
  let start_button = button commands "Avvia incontro" "start" in
  let undo_button = button commands "Annulla ultimo punto" "undo" in
  let reset_button = button commands "Azzera incontro" "reset" in
  let error = paragraph section "" in
  error##setAttribute (Js.string "role") (Js.string "alert");
  let scoreboard = element "div" in
  scoreboard##setAttribute (Js.string "aria-live") (Js.string "polite");
  scoreboard##setAttribute (Js.string "aria-atomic") (Js.string "true");
  append section scoreboard;
  let status = paragraph scoreboard "" in
  let score_a = paragraph scoreboard "" in
  let score_b = paragraph scoreboard "" in
  let result = paragraph scoreboard "" in
  let points = element "div" in
  append section points;
  let point_a = button points "+1 Squadra A" "point-a" in
  let point_b = button points "+1 Squadra B" "point-b" in
  let recap_heading = element "h2" in
  set_text recap_heading "Set conclusi";
  append section recap_heading;
  let recap_names = paragraph section "" in
  let recap = element "ol" in
  append section recap;
  let state = ref initial in
  let history : state list ref = ref [] in
  let team_a = ref "Squadra A" in
  let team_b = ref "Squadra B" in
  let render () =
    let current = !state in
    let final_winner = winner current in
    let won_a, won_b = sets_won current.completed in
    let playable = current.started && final_winner = None in
    input_a##.disabled := Js.bool current.started;
    input_b##.disabled := Js.bool current.started;
    start_button##.disabled := Js.bool current.started;
    undo_button##.disabled := Js.bool (!history = []);
    point_a##.disabled := Js.bool (not playable);
    point_b##.disabled := Js.bool (not playable);
    set_text point_a ("+1 " ^ !team_a);
    set_text point_b ("+1 " ^ !team_b);
    let set_number =
      List.length current.completed + (if final_winner = None then 1 else 0)
    in
    set_text status
      (if not current.started then "Imposta i nomi e avvia l'incontro (al meglio di cinque set)."
       else if final_winner <> None then
         Printf.sprintf "Incontro concluso — set finale: %d" set_number
       else
         Printf.sprintf "Set corrente: %d — soglia %d, vantaggio minimo 2"
           set_number (if set_number = 5 then 15 else 25));
    set_text score_a
      (Printf.sprintf "%s — punti: %d — set vinti: %d"
         !team_a current.points_a won_a);
    set_text score_b
      (Printf.sprintf "%s — punti: %d — set vinti: %d"
         !team_b current.points_b won_b);
    set_text result
      (match final_winner with
       | None -> ""
       | Some a -> "Vincitore: " ^ (if a then !team_a else !team_b));
    set_text recap_names
      (if current.completed = [] then "Nessun set concluso."
       else !team_a ^ " / " ^ !team_b);
    recap##.innerHTML := Js.string "";
    List.iteri
      (fun index (a, b) ->
        let item = element "li" in
        set_text item (Printf.sprintf "Set %d: %d–%d" (index + 1) a b);
        append recap item)
      current.completed
  in
  let award to_a =
    let before = !state in
    if before.started && winner before = None then begin
      let a = before.points_a + (if to_a then 1 else 0) in
      let b = before.points_b + (if to_a then 0 else 1) in
      let threshold = if List.length before.completed = 4 then 15 else 25 in
      let after = { before with points_a = a; points_b = b } in
      let after =
        if max a b >= threshold && abs (a - b) >= 2 then begin
          let closed = { after with completed = before.completed @ [(a, b)] } in
          match winner closed with
          | Some _ -> closed
          | None -> { closed with points_a = 0; points_b = 0 }
        end else after
      in
      history := before :: !history;
      state := after;
      render ()
    end
  in
  start_button##.onclick := Dom_html.handler (fun _ ->
    if not (!state).started then begin
      let a = String.trim (Js.to_string input_a##.value) in
      let b = String.trim (Js.to_string input_b##.value) in
      if a = "" || b = "" then
        set_text error "Inserisci entrambi i nomi delle squadre."
      else begin
        team_a := a;
        team_b := b;
        input_a##.value := Js.string a;
        input_b##.value := Js.string b;
        set_text error "";
        history := [];
        state := { initial with started = true };
        render ()
      end
    end;
    Js._false);
  point_a##.onclick := Dom_html.handler (fun _ -> award true; Js._false);
  point_b##.onclick := Dom_html.handler (fun _ -> award false; Js._false);
  undo_button##.onclick := Dom_html.handler (fun _ ->
    (match !history with
     | [] -> ()
     | previous :: rest ->
         history := rest;
         state := previous;
         render ());
    Js._false);
  reset_button##.onclick := Dom_html.handler (fun _ ->
    state := initial;
    history := [];
    team_a := Js.to_string input_a##.value;
    team_b := Js.to_string input_b##.value;
    set_text error "";
    render ();
    Js._false);
  render ()
