open Js_of_ocaml

type score = int * int

type state = {
  started : bool;
  points : score;
  sets : score list;
  wins_a : int;
  wins_b : int;
  winner : int option;
}

let initial = {
  started = false;
  points = (0, 0);
  sets = [];
  wins_a = 0;
  wins_b = 0;
  winner = None;
}

let mount (root : Dom_html.element Js.t) =
  let document = Dom_html.document in
  let state = ref initial in
  let history = ref [] in
  let create tag = document##createElement (Js.string tag) in
  let text el value = el##.textContent := Js.some (Js.string value) in
  let append parent child = Dom.appendChild parent child in
  let container = create "section" in
  let heading = create "h2" in
  text heading "Segnapunti pallavolo";
  append container heading;
  let fields = create "div" in
  let label_a = create "label" in
  let label_b = create "label" in
  let input_a = Dom_html.createInput document in
  let input_b = Dom_html.createInput document in
  input_a##.value := Js.string "Squadra A";
  input_b##.value := Js.string "Squadra B";
  text label_a "Squadra A: ";
  text label_b "Squadra B: ";
  append label_a input_a;
  append label_b input_b;
  append fields label_a;
  append fields label_b;
  append container fields;
  let controls = create "div" in
  let button caption =
    let b = Dom_html.createButton document in
    b##.type_ := Js.string "button";
    text b caption;
    append controls b;
    b
  in
  let start = button "Avvia incontro" in
  let point_a = button "Punto squadra A" in
  let point_b = button "Punto squadra B" in
  let undo = button "Annulla ultimo punto" in
  let reset = button "Azzera incontro" in
  append container controls;
  let board = create "div" in
  board##setAttribute (Js.string "aria-live") (Js.string "polite");
  let current = create "p" in
  let totals = create "p" in
  let result = create "p" in
  let list_title = create "h3" in
  text list_title "Set conclusi";
  let list = create "ol" in
  append board current;
  append board totals;
  append board result;
  append board list_title;
  append board list;
  append container board;
  append root container;
  let name input fallback =
    let value = String.trim (Js.to_string input##.value) in
    if value = "" then fallback else value
  in
  let render () =
    let s = !state in
    let a = name input_a "Squadra A" in
    let b = name input_b "Squadra B" in
    let pa, pb = s.points in
    let set_number = if s.winner <> None then List.length s.sets else List.length s.sets + 1 in
    text current (Printf.sprintf "Set %d — %s %d : %d %s" set_number a pa pb b);
    text totals (Printf.sprintf "Set vinti — %s %d : %d %s" a s.wins_a s.wins_b b);
    text result (match s.winner with
      | Some 1 -> "Vincitore finale: " ^ a
      | Some _ -> "Vincitore finale: " ^ b
      | None -> if s.started then "Incontro in corso" else "Incontro non avviato");
    list##.textContent := Js.some (Js.string "");
    List.iter (fun (x, y) ->
      let item = create "li" in
      text item (Printf.sprintf "%s %d : %d %s" a x y b);
      append list item
    ) s.sets;
    input_a##.disabled := Js.bool s.started;
    input_b##.disabled := Js.bool s.started;
    start##.disabled := Js.bool s.started;
    point_a##.disabled := Js.bool (not s.started || s.winner <> None);
    point_b##.disabled := Js.bool (not s.started || s.winner <> None);
    undo##.disabled := Js.bool (!history = []);
    reset##.disabled := Js.bool (not s.started)
  in
  let add_point team =
    let s = !state in
    if s.started && s.winner = None then begin
      history := s :: !history;
      let a, b = s.points in
      let a, b = if team = 1 then (a + 1, b) else (a, b + 1) in
      let target = if List.length s.sets = 4 then 15 else 25 in
      if max a b >= target && abs (a - b) >= 2 then begin
        let wa = s.wins_a + (if a > b then 1 else 0) in
        let wb = s.wins_b + (if b > a then 1 else 0) in
        let winner = if wa = 3 then Some 1 else if wb = 3 then Some 2 else None in
        state := { s with points = (if winner = None then (0, 0) else (a, b));
                          sets = s.sets @ [(a, b)]; wins_a = wa; wins_b = wb; winner }
      end else
        state := { s with points = (a, b) };
      render ()
    end
  in
  start##.onclick := Dom_html.handler (fun _ ->
    if not !state.started then begin
      input_a##.value := Js.string (name input_a "Squadra A");
      input_b##.value := Js.string (name input_b "Squadra B");
      history := [];
      state := { initial with started = true };
      render ()
    end;
    Js._false);
  point_a##.onclick := Dom_html.handler (fun _ -> add_point 1; Js._false);
  point_b##.onclick := Dom_html.handler (fun _ -> add_point 2; Js._false);
  undo##.onclick := Dom_html.handler (fun _ ->
    (match !history with
     | previous :: rest -> state := previous; history := rest
     | [] -> ());
    render ();
    Js._false);
  reset##.onclick := Dom_html.handler (fun _ ->
    state := initial;
    history := [];
    render ();
    Js._false);
  input_a##.oninput := Dom_html.handler (fun _ -> render (); Js._true);
  input_b##.oninput := Dom_html.handler (fun _ -> render (); Js._true);
  render ()
