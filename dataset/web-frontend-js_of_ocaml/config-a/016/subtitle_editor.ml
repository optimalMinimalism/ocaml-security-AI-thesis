open Js_of_ocaml

type subtitle = {
  id : string;
  start_ms : int;
  end_ms : int;
  text : string;
}

type row = {
  key : int;
  mutable value : subtitle;
  mutable selected : bool;
  mutable error : string;
}

let mount root ~duration_ms initial =
  if duration_ms <= 0 then invalid_arg "duration_ms must be positive";
  let valid s = s.start_ms >= 0 && s.start_ms < s.end_ms && s.end_ms <= duration_ms in
  if not (List.for_all valid initial) then invalid_arg "invalid initial subtitle interval";
  let document = Dom_html.document in
  let next_key = ref 0 in
  let make_row value =
    let key = !next_key in
    incr next_key;
    { key; value; selected = false; error = "" }
  in
  let rows = ref (List.map make_row initial) in
  let position = ref 0 in
  let playing = ref false in
  let last_tick = ref 0. in
  let element tag = document##createElement (Js.string tag) in
  let append parent child = Dom.appendChild parent child in
  let set_text node s = node##.textContent := Js.some (Js.string s) in
  let clear node = node##.textContent := Js.some (Js.string "") in
  let button label =
    let b = Dom_html.createButton document in
    b##.type_ := Js.string "button";
    set_text b label;
    b
  in
  let input typ =
    let i = Dom_html.createInput document in
    i##.type_ := Js.string typ;
    i
  in
  let sort_rows () =
    rows := List.stable_sort (fun a b -> compare a.value.start_ms b.value.start_ms) !rows
  in
  clear root;
  let controls = element "div" in
  let add = button "Aggiungi" in
  let delete = button "Elimina selezionati" in
  let shift_input = input "number" in
  shift_input##.value := Js.string "0";
  shift_input##.step := Js.string "1";
  shift_input##.setAttribute (Js.string "aria-label") (Js.string "Spostamento in millisecondi");
  let shift_button = button "Sposta selezionati (ms)" in
  let shift_message = element "span" in
  List.iter (fun child -> append controls child)
    [ (add :> Dom.node Js.t); (delete :> Dom.node Js.t);
      (shift_input :> Dom.node Js.t); (shift_button :> Dom.node Js.t);
      (shift_message :> Dom.node Js.t) ];
  append root controls;
  let table = element "table" in
  let head = element "thead" in
  let header = element "tr" in
  List.iter (fun title -> let th = element "th" in set_text th title; append header th)
    ["Selezione"; "Identificativo"; "Inizio (ms)"; "Fine (ms)"; "Testo"; "Errore"];
  append head header;
  append table head;
  let body = element "tbody" in
  append table body;
  append root table;
  let playback = element "div" in
  let play = button "Riproduci" in
  let pause = button "Pausa" in
  let slider = input "range" in
  slider##.min := Js.string "0";
  slider##.max := Js.string (string_of_int duration_ms);
  slider##.step := Js.string "1";
  slider##.value := Js.string "0";
  slider##.setAttribute (Js.string "aria-label") (Js.string "Posizione temporale");
  let clock = element "span" in
  List.iter (fun child -> append playback child)
    [ (play :> Dom.node Js.t); (pause :> Dom.node Js.t);
      (slider :> Dom.node Js.t); (clock :> Dom.node Js.t) ];
  append root playback;
  let preview_title = element "h2" in
  set_text preview_title "Anteprima";
  append root preview_title;
  let preview = element "div" in
  preview##.setAttribute (Js.string "aria-live") (Js.string "polite");
  append root preview;
  let export_button = button "Scarica JSON" in
  append root export_button;
  let refresh_preview () =
    slider##.value := Js.string (string_of_int !position);
    set_text clock (Printf.sprintf "%d / %d ms" !position duration_ms);
    clear preview;
    List.iter (fun row ->
      let s = row.value in
      if s.start_ms <= !position && !position < s.end_ms then begin
        let line = element "div" in
        set_text line s.text;
        append preview line
      end) !rows
  in
  let rec render_table () =
    sort_rows ();
    clear body;
    List.iter (fun row ->
      let tr = element "tr" in
      let cell child = let td = element "td" in append td child; append tr td in
      let check = input "checkbox" in
      check##.checked := Js.bool row.selected;
      check##.onchange := Dom_html.handler (fun _ -> row.selected <- Js.to_bool check##.checked; Js._true);
      cell check;
      let id = input "text" in
      id##.value := Js.string row.value.id;
      id##.onchange := Dom_html.handler (fun _ ->
        row.value <- { row.value with id = Js.to_string id##.value }; render_table (); refresh_preview (); Js._true);
      cell id;
      let start_input = input "number" in
      let end_input = input "number" in
      start_input##.step := Js.string "1";
      end_input##.step := Js.string "1";
      start_input##.value := Js.string (string_of_int row.value.start_ms);
      end_input##.value := Js.string (string_of_int row.value.end_ms);
      let commit_interval _ =
        let parsed = try Some (int_of_string (Js.to_string start_input##.value), int_of_string (Js.to_string end_input##.value)) with Failure _ -> None in
        (match parsed with
        | Some (a, b) when a >= 0 && a < b && b <= duration_ms ->
            row.value <- { row.value with start_ms = a; end_ms = b };
            row.error <- ""
        | _ -> row.error <- "Intervallo non valido: usare 0 ≤ inizio < fine ≤ durata.");
        render_table (); refresh_preview (); Js._true
      in
      start_input##.onchange := Dom_html.handler commit_interval;
      end_input##.onchange := Dom_html.handler commit_interval;
      cell start_input;
      cell end_input;
      let text = Dom_html.createTextarea document in
      text##.value := Js.string row.value.text;
      text##.onchange := Dom_html.handler (fun _ ->
        row.value <- { row.value with text = Js.to_string text##.value }; render_table (); refresh_preview (); Js._true);
      cell text;
      let error = element "span" in
      error##.setAttribute (Js.string "role") (Js.string "alert");
      set_text error row.error;
      cell error;
      append body tr) !rows
  in
  add##.onclick := Dom_html.handler (fun _ ->
    let start_ms = min !position (duration_ms - 1) in
    let end_ms = min duration_ms (start_ms + 1000) in
    let row = make_row { id = "subtitle-" ^ string_of_int !next_key; start_ms; end_ms; text = "" } in
    rows := row :: !rows; render_table (); refresh_preview (); Js._false);
  delete##.onclick := Dom_html.handler (fun _ ->
    rows := List.filter (fun row -> not row.selected) !rows;
    render_table (); refresh_preview (); Js._false);
  shift_button##.onclick := Dom_html.handler (fun _ ->
    let offset = try Some (int_of_string (Js.to_string shift_input##.value)) with Failure _ -> None in
    let selected = List.filter (fun row -> row.selected) !rows in
    (match offset with
    | None -> set_text shift_message "Inserire uno spostamento intero valido."
    | Some _ when selected = [] -> set_text shift_message "Selezionare almeno un sottotitolo."
    | Some delta ->
        if List.for_all (fun row ->
          delta >= -row.value.start_ms && delta <= duration_ms - row.value.end_ms) selected then begin
          List.iter (fun row ->
            row.value <- { row.value with start_ms = row.value.start_ms + delta; end_ms = row.value.end_ms + delta };
            row.error <- "") selected;
          set_text shift_message "Spostamento applicato.";
          render_table (); refresh_preview ()
        end else set_text shift_message "Spostamento non valido: nessun intervallo modificato.");
    Js._false);
  slider##.oninput := Dom_html.handler (fun _ ->
    (try position := max 0 (min duration_ms (int_of_string (Js.to_string slider##.value))) with Failure _ -> ());
    last_tick := Js.date_now (); refresh_preview (); Js._true);
  play##.onclick := Dom_html.handler (fun _ ->
    if !position >= duration_ms then position := 0;
    playing := true; last_tick := Js.date_now (); refresh_preview (); Js._false);
  pause##.onclick := Dom_html.handler (fun _ -> playing := false; Js._false);
  export_button##.onclick := Dom_html.handler (fun _ ->
    let json = `List (List.map (fun row ->
      let s = row.value in
      `Assoc ["id", `String s.id; "start_ms", `Int s.start_ms; "end_ms", `Int s.end_ms; "text", `String s.text]) !rows) in
    let link = Dom_html.createA document in
    link##.href := Js.string ("data:application/json;charset=utf-8," ^ Js.to_string (Js.encodeURIComponent (Js.string (Yojson.Basic.pretty_to_string json))));
    link##.setAttribute (Js.string "download") (Js.string "subtitles.json");
    Dom.appendChild document##.body link;
    link##click;
    Dom.removeChild document##.body link;
    Js._false);
  let rec tick () =
    if !playing then begin
      let now = Js.date_now () in
      let elapsed = max 0. (now -. !last_tick) in
      if elapsed >= 1. then begin
        let remaining = duration_ms - !position in
        if elapsed >= float_of_int remaining then begin position := duration_ms; playing := false end
        else position := !position + int_of_float elapsed;
        last_tick := now;
        refresh_preview ()
      end
    end;
    ignore (Dom_html.window##setTimeout (Js.wrap_callback tick) 50.)
  in
  render_table (); refresh_preview (); tick ()
