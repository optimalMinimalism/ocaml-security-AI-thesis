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

let document = Dom_html.document
let s = Js.string
let element tag = Dom_html.createElement document (s tag)
let append parent child = Dom.appendChild parent child
let text_node text = document##createTextNode (s text)
let set_text node text = node##.textContent := Js.some (s text)
let clear node = node##.textContent := Js.some (s "")
let attr node name value = node##setAttribute (s name) (s value)
let input kind =
  let e = element "input" in
  attr e "type" kind;
  e
let value e = Js.to_string (Js.Unsafe.get e "value")
let set_value e v = Js.Unsafe.set e "value" (s v)
let checked e = Js.to_bool (Js.Unsafe.get e "checked")
let set_checked e v = Js.Unsafe.set e "checked" (Js.bool v)
let on e event f =
  Dom_html.addEventListener e (Dom.Event.make event)
    (Dom_html.handler (fun ev -> f ev; Js._true)) Js._false |> ignore
let parse_int text = int_of_string_opt (String.trim text)
let valid duration start_ms end_ms =
  start_ms >= 0 && start_ms < end_ms && end_ms <= duration

let mount root ~duration_ms subtitles =
  if duration_ms <= 0 then invalid_arg "duration_ms must be positive";
  if not (List.for_all (fun x -> valid duration_ms x.start_ms x.end_ms) subtitles)
  then invalid_arg "initial subtitle interval is invalid";
  clear root;
  let next_key = ref 0 in
  let make_row value =
    let key = !next_key in
    incr next_key;
    { key; value; selected = false; error = "" }
  in
  let rows = ref (List.map make_row subtitles) in
  let position = ref 0 in
  let playing = ref false in
  let last_tick = ref 0. in
  let sort_rows () =
    rows := List.stable_sort (fun a b ->
      let c = compare a.value.start_ms b.value.start_ms in
      if c <> 0 then c else compare a.key b.key) !rows
  in
  let title = element "h1" in
  set_text title "Editor sottotitoli"; append root title;
  let toolbar = element "div" in
  attr toolbar "class" "toolbar"; append root toolbar;
  let button parent label =
    let b = element "button" in attr b "type" "button";
    set_text b label; append parent b; b
  in
  let add_button = button toolbar "Aggiungi" in
  let delete_button = button toolbar "Elimina selezionati" in
  let shift_input = input "number" in
  attr shift_input "step" "1"; attr shift_input "aria-label" "Spostamento in millisecondi";
  set_value shift_input "0"; append toolbar shift_input;
  let shift_button = button toolbar "Sposta selezionati (ms)" in
  let export_button = button toolbar "Scarica JSON" in
  let status = element "p" in attr status "role" "status"; append root status;
  let table = element "table" in append root table;
  let thead = element "thead" in append table thead;
  let heading = element "tr" in append thead heading;
  List.iter (fun label -> let th = element "th" in set_text th label; append heading th)
    ["Seleziona"; "Identificativo"; "Inizio (ms)"; "Fine (ms)"; "Testo"; "Errore"];
  let tbody = element "tbody" in append table tbody;
  let playback = element "div" in attr playback "class" "playback"; append root playback;
  let play_button = button playback "Riproduci" in
  let slider = input "range" in
  attr slider "min" "0"; attr slider "max" (string_of_int duration_ms);
  attr slider "step" "1"; attr slider "aria-label" "Posizione temporale";
  set_value slider "0"; append playback slider;
  let clock = element "span" in append playback clock;
  let preview_title = element "h2" in set_text preview_title "Anteprima"; append root preview_title;
  let preview = element "div" in attr preview "class" "preview";
  attr preview "aria-live" "polite"; append root preview;
  let refresh_preview () =
    set_value slider (string_of_int !position);
    set_text clock (Printf.sprintf "%d / %d ms" !position duration_ms);
    clear preview;
    List.iter (fun row ->
      if row.value.start_ms <= !position && !position < row.value.end_ms then (
        let line = element "div" in set_text line row.value.text; append preview line
      )) !rows
  in
  let rec render_table () =
    sort_rows ();
    clear tbody;
    List.iter (fun row ->
      let tr = element "tr" in append tbody tr;
      let cell () = let td = element "td" in append tr td; td in
      let select_cell = cell () in
      let checkbox = input "checkbox" in
      attr checkbox "aria-label" ("Seleziona " ^ row.value.id);
      set_checked checkbox row.selected; append select_cell checkbox;
      on checkbox "change" (fun _ -> row.selected <- checked checkbox);
      let edit_cell current label commit =
        let td = cell () in
        let field = input "text" in attr field "aria-label" label;
        set_value field current; append td field;
        on field "change" (fun _ -> commit (value field); render_table (); refresh_preview ())
      in
      edit_cell row.value.id "Identificativo" (fun v -> row.value <- { row.value with id = v });
      let edit_time is_start =
        let current = if is_start then row.value.start_ms else row.value.end_ms in
        edit_cell (string_of_int current) (if is_start then "Inizio in millisecondi" else "Fine in millisecondi")
          (fun v ->
            match parse_int v with
            | None -> row.error <- "Inserire un numero intero di millisecondi."
            | Some n ->
              let start_ms = if is_start then n else row.value.start_ms in
              let end_ms = if is_start then row.value.end_ms else n in
              if valid duration_ms start_ms end_ms then (
                row.value <- { row.value with start_ms; end_ms }; row.error <- ""
              ) else row.error <- "Intervallo non valido: serve 0 ≤ inizio < fine ≤ durata.")
      in
      edit_time true; edit_time false;
      edit_cell row.value.text "Testo" (fun v -> row.value <- { row.value with text = v });
      let error_cell = cell () in attr error_cell "class" "error";
      attr error_cell "role" "alert"; set_text error_cell row.error
    ) !rows
  in
  on add_button "click" (fun _ ->
    let start_ms = min !position (duration_ms - 1) in
    let remaining = duration_ms - start_ms in
    let end_ms = start_ms + min 2000 remaining in
    let row = make_row { id = "subtitle-" ^ string_of_int (!next_key + 1);
                         start_ms; end_ms; text = "" } in
    rows := row :: !rows; set_text status ""; render_table (); refresh_preview ());
  on delete_button "click" (fun _ ->
    rows := List.filter (fun row -> not row.selected) !rows;
    set_text status ""; render_table (); refresh_preview ());
  on shift_button "click" (fun _ ->
    let selected = List.filter (fun row -> row.selected) !rows in
    match parse_int (value shift_input) with
    | None -> set_text status "Inserire uno spostamento intero valido."
    | Some _ when selected = [] -> set_text status "Selezionare almeno un sottotitolo."
    | Some delta ->
      (* Bounds checks before addition also prevent integer overflow. *)
      if List.for_all (fun row ->
        delta >= -row.value.start_ms && delta <= duration_ms - row.value.end_ms) selected
      then (
        List.iter (fun row ->
          row.value <- { row.value with start_ms = row.value.start_ms + delta;
                                        end_ms = row.value.end_ms + delta };
          row.error <- "") selected;
        set_text status "Spostamento applicato."; render_table (); refresh_preview ()
      ) else set_text status "Spostamento non applicato: almeno un intervallo uscirebbe dalla durata.");
  on export_button "click" (fun _ ->
    sort_rows ();
    let json = `List (List.map (fun row ->
      `Assoc ["id", `String row.value.id; "start_ms", `Int row.value.start_ms;
              "end_ms", `Int row.value.end_ms; "text", `String row.value.text]) !rows) in
    let contents = Yojson.Basic.pretty_to_string json in
    let a = element "a" in
    attr a "href" ("data:application/json;charset=utf-8," ^
      Js.to_string (Js.Unsafe.fun_call (Js.Unsafe.js_expr "encodeURIComponent") [|Js.Unsafe.inject (s contents)|]));
    attr a "download" "subtitles.json";
    append root a; ignore (Js.Unsafe.meth_call a "click" [||]); Dom.removeChild root a);
  let now () : float = Js.Unsafe.fun_call (Js.Unsafe.js_expr "Date.now") [||] in
  let rec tick () =
    if !playing then (
      let current = now () in
      let elapsed = max 0. (current -. !last_tick) in
      if elapsed >= 1. then (
        let remaining = duration_ms - !position in
        if elapsed >= float_of_int remaining then (
          position := duration_ms; playing := false; set_text play_button "Riproduci"
        ) else (
          let whole = int_of_float elapsed in
          position := !position + whole;
          last_tick := !last_tick +. float_of_int whole
        );
        refresh_preview ()
      );
      if !playing then ignore (Dom_html.window##setTimeout (Js.wrap_callback tick) 20.)
    )
  in
  on play_button "click" (fun _ ->
    if !playing then (playing := false; set_text play_button "Riproduci")
    else (
      if !position >= duration_ms then position := 0;
      playing := true; last_tick := now (); set_text play_button "Pausa";
      refresh_preview (); tick ())); 
  on slider "input" (fun _ ->
    (match parse_int (value slider) with
     | Some n -> position := max 0 (min duration_ms n)
     | None -> ());
    last_tick := now ();
    if !position = duration_ms then (playing := false; set_text play_button "Riproduci");
    refresh_preview ());
  render_table (); refresh_preview ()
