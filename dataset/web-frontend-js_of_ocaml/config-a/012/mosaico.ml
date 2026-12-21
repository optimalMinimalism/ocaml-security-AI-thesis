open Js_of_ocaml

let size = 16
let cell_count = size * size
let history_limit = 20

type tool = Pencil | Fill

type change = { position : int; before : int; after : int }

let mount container palette_input =
  if Array.length palette_input <> 8 then
    invalid_arg "Mosaico.mount: la tavolozza deve contenere otto colori";
  let palette = Array.copy palette_input in
  for i = 0 to 7 do
    for j = i + 1 to 7 do
      if palette.(i) = palette.(j) then
        invalid_arg "Mosaico.mount: i colori della tavolozza devono essere distinti"
    done
  done;
  let document = Dom_html.document in
  let grid = Array.make cell_count 0 in
  let active = ref 0 in
  let tool = ref Pencil in
  let undo_stack = ref [] in
  let redo_stack = ref [] in
  let create tag = document##createElement (Js.string tag) in
  let set_text element text = element##.textContent := Js.some (Js.string text) in
  let set_attr element name value =
    element##setAttribute (Js.string name) (Js.string value)
  in
  let append parent child = Dom.appendChild parent child in
  let button label =
    let element = create "button" in
    set_attr element "type" "button";
    set_text element label;
    element
  in
  container##.textContent := Js.some (Js.string "");
  let root = create "div" in
  set_attr root "class" "mosaico";
  append container root;
  let controls = create "div" in
  set_attr controls "class" "controls";
  append root controls;
  let pencil_button = button "Matita" in
  let fill_button = button "Riempimento" in
  let undo_button = button "Annulla" in
  let redo_button = button "Ripeti" in
  let export_button = button "Esporta JSON" in
  List.iter (append controls) [pencil_button; fill_button; undo_button; redo_button; export_button];
  let palette_box = create "div" in
  set_attr palette_box "class" "palette";
  append root palette_box;
  let palette_buttons = Array.init 8 (fun i ->
    let b = button (string_of_int (i + 1)) in
    set_attr b "class" "swatch";
    set_attr b "style" ("background-color: " ^ palette.(i));
    set_attr b "aria-label" (Printf.sprintf "Colore %d: %s" (i + 1) palette.(i));
    append palette_box b;
    b
  ) in
  let grid_box = create "div" in
  set_attr grid_box "class" "grid";
  set_attr grid_box "aria-label" "Griglia mosaico 16 per 16";
  append root grid_box;
  let cells = Array.init cell_count (fun i ->
    let b = button "" in
    set_attr b "class" "cell";
    set_attr b "aria-label" (Printf.sprintf "Riga %d, colonna %d" (i / size + 1) (i mod size + 1));
    append grid_box b;
    b
  ) in
  let summary = create "ul" in
  set_attr summary "class" "summary";
  append root summary;
  let summary_items = Array.init 8 (fun _ ->
    let item = create "li" in
    append summary item;
    item
  ) in
  let render () =
    let counts = Array.make 8 0 in
    Array.iteri (fun i color ->
      counts.(color) <- counts.(color) + 1;
      set_attr cells.(i) "style" ("background-color: " ^ palette.(color));
      set_attr cells.(i) "title" (Printf.sprintf "Colore %d: %s" (color + 1) palette.(color))
    ) grid;
    Array.iteri (fun i b ->
      set_attr b "aria-pressed" (string_of_bool (i = !active))
    ) palette_buttons;
    set_attr pencil_button "aria-pressed" (string_of_bool (!tool = Pencil));
    set_attr fill_button "aria-pressed" (string_of_bool (!tool = Fill));
    if !undo_stack = [] then set_attr undo_button "disabled" "" else undo_button##removeAttribute (Js.string "disabled");
    if !redo_stack = [] then set_attr redo_button "disabled" "" else redo_button##removeAttribute (Js.string "disabled");
    Array.iteri (fun i item ->
      set_text item (Printf.sprintf "%d. %s: %d celle" (i + 1) palette.(i) counts.(i))
    ) summary_items
  in
  let on_click element action =
    ignore (Dom_html.addEventListener element Dom_html.Event.click
      (Dom_html.handler (fun _ -> action (); Js._false)) Js._false)
  in
  let rec take n xs =
    if n = 0 then [] else match xs with [] -> [] | x :: rest -> x :: take (n - 1) rest
  in
  let apply changes forward =
    List.iter (fun change ->
      grid.(change.position) <- if forward then change.after else change.before
    ) changes
  in
  let commit changes =
    if changes <> [] then begin
      apply changes true;
      undo_stack := take history_limit (changes :: !undo_stack);
      redo_stack := [];
      render ()
    end
  in
  let paint position =
    let original = grid.(position) in
    if original <> !active then begin
      let color = !active in
      match !tool with
      | Pencil -> commit [{ position; before = original; after = color }]
      | Fill ->
          let seen = Array.make cell_count false in
          let pending = Queue.create () in
          let changes = ref [] in
          let enqueue p =
            if not seen.(p) && grid.(p) = original then begin
              seen.(p) <- true;
              Queue.add p pending
            end
          in
          enqueue position;
          while not (Queue.is_empty pending) do
            let p = Queue.take pending in
            changes := { position = p; before = original; after = color } :: !changes;
            let row = p / size and col = p mod size in
            if row > 0 then enqueue (p - size);
            if row + 1 < size then enqueue (p + size);
            if col > 0 then enqueue (p - 1);
            if col + 1 < size then enqueue (p + 1)
          done;
          commit !changes
    end
  in
  Array.iteri (fun i b -> on_click b (fun () -> active := i; render ())) palette_buttons;
  Array.iteri (fun i b -> on_click b (fun () -> paint i)) cells;
  on_click pencil_button (fun () -> tool := Pencil; render ());
  on_click fill_button (fun () -> tool := Fill; render ());
  on_click undo_button (fun () ->
    match !undo_stack with
    | [] -> ()
    | operation :: rest ->
        undo_stack := rest;
        apply operation false;
        redo_stack := operation :: !redo_stack;
        render ());
  on_click redo_button (fun () ->
    match !redo_stack with
    | [] -> ()
    | operation :: rest ->
        redo_stack := rest;
        apply operation true;
        undo_stack := take history_limit (operation :: !undo_stack);
        render ());
  on_click export_button (fun () ->
    let rows = List.init size (fun row ->
      `List (List.init size (fun col -> `Int grid.(row * size + col)))
    ) in
    let json = `Assoc [
      ("width", `Int size);
      ("height", `Int size);
      ("palette", `List (Array.to_list (Array.map (fun color -> `String color) palette)));
      ("cells", `List rows)
    ] in
    let data = Yojson.Basic.to_string json in
    let anchor = create "a" in
    let encode = Js.Unsafe.js_expr "encodeURIComponent" in
    let encoded : Js.js_string Js.t = Js.Unsafe.fun_call encode [| Js.Unsafe.inject (Js.string data) |] in
    set_attr anchor "href" ("data:application/json;charset=utf-8," ^ Js.to_string encoded);
    set_attr anchor "download" "mosaico.json";
    append root anchor;
    ignore (Js.Unsafe.meth_call anchor "click" [||]);
    Dom.removeChild root anchor);
  render ()
