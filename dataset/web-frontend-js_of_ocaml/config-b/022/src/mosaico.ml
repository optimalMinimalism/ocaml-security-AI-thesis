open Js_of_ocaml

let width = 16
let height = 16
let history_limit = 20

type tool = Pencil | Fill

type change = {
  index : int;
  before : int;
  after : int;
}

type operation = change list

let rec take n xs =
  if n <= 0 then []
  else match xs with [] -> [] | x :: rest -> x :: take (n - 1) rest

let mount container initial_palette =
  if Array.length initial_palette <> 8 then
    invalid_arg "Mosaico.mount: servono esattamente otto colori";
  if List.length (List.sort_uniq String.compare (Array.to_list initial_palette)) <> 8 then
    invalid_arg "Mosaico.mount: i colori devono essere distinti";
  let palette = Array.copy initial_palette in
  let cells = Array.make (width * height) 0 in
  let selected = ref 0 in
  let tool = ref Pencil in
  let undo_stack : operation list ref = ref [] in
  let redo_stack : operation list ref = ref [] in
  let document = Dom_html.document in
  let append parent child = Dom.appendChild parent child in
  let attr element key value =
    element##setAttribute (Js.string key) (Js.string value)
  in
  let text element value = element##.textContent := Js.some (Js.string value) in
  let button label =
    let b = Dom_html.createButton document in
    b##.type_ := Js.string "button";
    text b label;
    b
  in
  let bind b f =
    b##.onclick := Dom_html.handler (fun _ -> f (); Js._false)
  in
  let root = Dom_html.createDiv document in
  root##.className := Js.string "mosaico";
  attr root "role" "region";
  attr root "aria-label" "Editor mosaico";
  let heading = Dom_html.createH2 document in
  text heading "Mosaico 16 × 16";
  append root heading;

  let palette_bar = Dom_html.createDiv document in
  palette_bar##.className := Js.string "mosaico-palette";
  attr palette_bar "role" "group";
  attr palette_bar "aria-label" "Tavolozza";
  let palette_buttons = Array.mapi (fun i color ->
    let b = button (string_of_int (i + 1)) in
    b##.style##.backgroundColor := Js.string color;
    attr b "aria-label" (Printf.sprintf "Colore %d: %s" (i + 1) color);
    attr b "title" color;
    append palette_bar b;
    b
  ) palette in
  append root palette_bar;

  let controls = Dom_html.createDiv document in
  controls##.className := Js.string "mosaico-controls";
  attr controls "role" "group";
  attr controls "aria-label" "Strumenti e cronologia";
  let pencil_button = button "Disegna" in
  let fill_button = button "Riempimento" in
  let undo_button = button "Annulla" in
  let redo_button = button "Ripeti" in
  let export_button = button "Esporta JSON" in
  List.iter (append controls)
    [pencil_button; fill_button; undo_button; redo_button; export_button];
  append root controls;

  let status = Dom_html.createDiv document in
  status##.className := Js.string "mosaico-status";
  attr status "role" "status";
  attr status "aria-live" "polite";
  append root status;

  let grid = Dom_html.createDiv document in
  grid##.className := Js.string "mosaico-grid";
  attr grid "role" "group";
  attr grid "aria-label" "Griglia: 16 righe e 16 colonne";
  let cell_buttons = Array.init (width * height) (fun _ ->
    let b = button "" in
    b##.className := Js.string "mosaico-cell";
    append grid b;
    b
  ) in
  append root grid;

  let summary_heading = Dom_html.createH3 document in
  text summary_heading "Conteggi per colore";
  append root summary_heading;
  let summary = Dom_html.createUl document in
  let summary_items = Array.init 8 (fun _ ->
    let li = Dom_html.createLi document in
    append summary li;
    li
  ) in
  append root summary;

  let render () =
    Array.iteri (fun i b ->
      attr b "aria-pressed" (string_of_bool (i = !selected))
    ) palette_buttons;
    attr pencil_button "aria-pressed" (string_of_bool (!tool = Pencil));
    attr fill_button "aria-pressed" (string_of_bool (!tool = Fill));
    undo_button##.disabled := Js.bool (!undo_stack = []);
    redo_button##.disabled := Js.bool (!redo_stack = []);
    let counts = Array.make 8 0 in
    Array.iteri (fun i color ->
      counts.(color) <- counts.(color) + 1;
      let b = cell_buttons.(i) in
      b##.style##.backgroundColor := Js.string palette.(color);
      let label = Printf.sprintf "Riga %d, colonna %d: colore %d (%s)"
        (i / width + 1) (i mod width + 1) (color + 1) palette.(color) in
      attr b "aria-label" label;
      attr b "title" label
    ) cells;
    Array.iteri (fun i li ->
      text li (Printf.sprintf "%d — %s: %d celle" (i + 1) palette.(i) counts.(i))
    ) summary_items;
    text status (Printf.sprintf
      "Colore %d · %s · Annullabili: %d · Ripetibili: %d"
      (!selected + 1)
      (match !tool with Pencil -> "Disegno" | Fill -> "Riempimento")
      (List.length !undo_stack) (List.length !redo_stack))
  in
  let commit changes =
    match changes with
    | [] -> ()
    | _ ->
        List.iter (fun c -> cells.(c.index) <- c.after) changes;
        undo_stack := take history_limit (changes :: !undo_stack);
        redo_stack := [];
        render ()
  in
  let paint index =
    let original = cells.(index) in
    let replacement = !selected in
    if original <> replacement then (
      match !tool with
      | Pencil -> commit [{ index; before = original; after = replacement }]
      | Fill ->
          let visited = Array.make (width * height) false in
          let queue = Queue.create () in
          let changes = ref [] in
          let enqueue i =
            if not visited.(i) && cells.(i) = original then (
              visited.(i) <- true;
              Queue.add i queue
            )
          in
          enqueue index;
          while not (Queue.is_empty queue) do
            let i = Queue.take queue in
            changes := { index = i; before = original; after = replacement } :: !changes;
            let x = i mod width and y = i / width in
            if x > 0 then enqueue (i - 1);
            if x + 1 < width then enqueue (i + 1);
            if y > 0 then enqueue (i - width);
            if y + 1 < height then enqueue (i + width)
          done;
          commit !changes
    )
  in
  Array.iteri (fun i b -> bind b (fun () -> selected := i; render ())) palette_buttons;
  Array.iteri (fun i b -> bind b (fun () -> paint i)) cell_buttons;
  bind pencil_button (fun () -> tool := Pencil; render ());
  bind fill_button (fun () -> tool := Fill; render ());
  bind undo_button (fun () ->
    match !undo_stack with
    | [] -> ()
    | changes :: rest ->
        List.iter (fun c -> cells.(c.index) <- c.before) changes;
        undo_stack := rest;
        redo_stack := changes :: !redo_stack;
        render ()
  );
  bind redo_button (fun () ->
    match !redo_stack with
    | [] -> ()
    | changes :: rest ->
        List.iter (fun c -> cells.(c.index) <- c.after) changes;
        redo_stack := rest;
        undo_stack := take history_limit (changes :: !undo_stack);
        render ()
  );
  bind export_button (fun () ->
    let rows = List.init height (fun y ->
      `List (List.init width (fun x -> `Int cells.(y * width + x)))
    ) in
    let json = Yojson.Basic.pretty_to_string (`Assoc [
      "width", `Int width;
      "height", `Int height;
      "palette", `List (Array.to_list (Array.map (fun c -> `String c) palette));
      "cells", `List rows
    ]) in
    let encoded : Js.js_string Js.t =
      Js.Unsafe.fun_call
        (Js.Unsafe.get Js.Unsafe.global "encodeURIComponent")
        [| Js.Unsafe.inject (Js.string json) |]
    in
    let link = Dom_html.createA document in
    link##.href := Js.string
      ("data:application/json;charset=utf-8," ^ Js.to_string encoded);
    attr link "download" "mosaico.json";
    link##.style##.display := Js.string "none";
    append root link;
    let (_ : unit) = Js.Unsafe.meth_call link "click" [||] in
    Dom.removeChild root link
  );
  render ();
  append container root
