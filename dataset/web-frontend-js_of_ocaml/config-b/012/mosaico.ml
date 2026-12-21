open Js_of_ocaml

let size = 16
let total = size * size
let history_limit = 20

type tool = Pencil | Fill

type change = { index : int; before : int; after : int }

let take n xs =
  let rec loop n xs =
    match n, xs with
    | 0, _ | _, [] -> []
    | n, x :: rest -> x :: loop (n - 1) rest
  in
  loop n xs

let mount root initial_palette =
  if Array.length initial_palette <> 8 then
    invalid_arg "Mosaico.mount: la tavolozza deve contenere otto colori";
  for i = 0 to 7 do
    for j = i + 1 to 7 do
      if initial_palette.(i) = initial_palette.(j) then
        invalid_arg "Mosaico.mount: i colori devono essere distinti"
    done
  done;
  let palette = Array.copy initial_palette in
  let document = Dom_html.document in
  let cells = Array.make total 0 in
  let counts = Array.make 8 0 in
  counts.(0) <- total;
  let active = ref 0 in
  let tool = ref Pencil in
  let undo_stack = ref [] in
  let redo_stack = ref [] in
  root##.innerHTML := Js.string "";
  let div () = Dom_html.createDiv document in
  let button text =
    let b = Dom_html.createButton document in
    b##.textContent := Js.some (Js.string text);
    b##.type_ := Js.string "button";
    b
  in
  let append parent child = Dom.appendChild parent child in
  let controls = div () in
  let palette_view = div () in
  let grid = div () in
  let summary = div () in
  let pencil_button = button "Matita" in
  let fill_button = button "Riempimento" in
  let undo_button = button "Annulla" in
  let redo_button = button "Ripeti" in
  let export_button = button "Esporta JSON" in
  append root controls;
  append root palette_view;
  append root grid;
  append root summary;
  List.iter (append controls) [pencil_button; fill_button; undo_button; redo_button; export_button];
  grid##.style##.display := Js.string "grid";
  grid##.style##.gridTemplateColumns := Js.string "repeat(16, 24px)";
  grid##.style##.width := Js.string "max-content";
  grid##setAttribute (Js.string "role") (Js.string "grid");
  let palette_buttons = Array.init 8 (fun i ->
    let b = button (string_of_int (i + 1)) in
    b##.style##.backgroundColor := Js.string palette.(i);
    b##setAttribute (Js.string "aria-label") (Js.string ("Colore " ^ string_of_int (i + 1) ^ ": " ^ palette.(i)));
    append palette_view b;
    b
  ) in
  let cell_buttons = Array.init total (fun i ->
    let b = button "" in
    b##.style##.width := Js.string "24px";
    b##.style##.height := Js.string "24px";
    b##.style##.padding := Js.string "0";
    b##.style##.border := Js.string "1px solid #777";
    b##setAttribute (Js.string "aria-label") (Js.string (Printf.sprintf "Riga %d, colonna %d" (i / size + 1) (i mod size + 1)));
    append grid b;
    b
  ) in
  let render () =
    Array.iteri (fun i b ->
      b##.style##.backgroundColor := Js.string palette.(cells.(i));
      b##setAttribute (Js.string "title") (Js.string (Printf.sprintf "Riga %d, colonna %d: colore %d" (i / size + 1) (i mod size + 1) (cells.(i) + 1)))
    ) cell_buttons;
    Array.iteri (fun i b ->
      b##setAttribute (Js.string "aria-pressed") (Js.string (if i = !active then "true" else "false"));
      b##.style##.outline := Js.string (if i = !active then "3px solid black" else "none")
    ) palette_buttons;
    pencil_button##setAttribute (Js.string "aria-pressed") (Js.string (if !tool = Pencil then "true" else "false"));
    fill_button##setAttribute (Js.string "aria-pressed") (Js.string (if !tool = Fill then "true" else "false"));
    undo_button##.disabled := Js.bool (!undo_stack = []);
    redo_button##.disabled := Js.bool (!redo_stack = []);
    summary##.textContent := Js.some (Js.string (String.concat " · " (Array.to_list (Array.mapi (fun i n -> Printf.sprintf "%d (%s): %d" (i + 1) palette.(i) n) counts))))
  in
  let apply forward changes =
    List.iter (fun change ->
      let old_color = cells.(change.index) in
      let new_color = if forward then change.after else change.before in
      counts.(old_color) <- counts.(old_color) - 1;
      counts.(new_color) <- counts.(new_color) + 1;
      cells.(change.index) <- new_color
    ) changes
  in
  let commit changes =
    if changes <> [] then begin
      apply true changes;
      undo_stack := take history_limit (changes :: !undo_stack);
      redo_stack := [];
      render ()
    end
  in
  let paint index =
    let original = cells.(index) in
    if original <> !active then begin
      let changes = match !tool with
        | Pencil -> [{ index; before = original; after = !active }]
        | Fill ->
          let seen = Array.make total false in
          let pending = Queue.create () in
          let result = ref [] in
          let enqueue i =
            if not seen.(i) && cells.(i) = original then begin
              seen.(i) <- true;
              Queue.add i pending
            end
          in
          enqueue index;
          while not (Queue.is_empty pending) do
            let i = Queue.take pending in
            result := { index = i; before = original; after = !active } :: !result;
            let row = i / size and col = i mod size in
            if row > 0 then enqueue (i - size);
            if row < size - 1 then enqueue (i + size);
            if col > 0 then enqueue (i - 1);
            if col < size - 1 then enqueue (i + 1)
          done;
          !result
      in
      commit changes
    end
  in
  Array.iteri (fun i b ->
    b##.onclick := Dom_html.handler (fun _ -> active := i; render (); Js._false)
  ) palette_buttons;
  Array.iteri (fun i b ->
    b##.onclick := Dom_html.handler (fun _ -> paint i; Js._false)
  ) cell_buttons;
  pencil_button##.onclick := Dom_html.handler (fun _ -> tool := Pencil; render (); Js._false);
  fill_button##.onclick := Dom_html.handler (fun _ -> tool := Fill; render (); Js._false);
  undo_button##.onclick := Dom_html.handler (fun _ ->
    (match !undo_stack with
     | [] -> ()
     | changes :: rest ->
       undo_stack := rest;
       apply false changes;
       redo_stack := take history_limit (changes :: !redo_stack);
       render ());
    Js._false
  );
  redo_button##.onclick := Dom_html.handler (fun _ ->
    (match !redo_stack with
     | [] -> ()
     | changes :: rest ->
       redo_stack := rest;
       apply true changes;
       undo_stack := take history_limit (changes :: !undo_stack);
       render ());
    Js._false
  );
  export_button##.onclick := Dom_html.handler (fun _ ->
    let rows = List.init size (fun row ->
      `List (List.init size (fun col -> `Int cells.(row * size + col)))
    ) in
    let json = `Assoc [
      "width", `Int size;
      "height", `Int size;
      "palette", `List (Array.to_list (Array.map (fun color -> `String color) palette));
      "cells", `List rows
    ] in
    let text = Yojson.Basic.to_string json in
    let encoded = Js.to_string (Js.encodeURIComponent (Js.string text)) in
    let link = Dom_html.createA document in
    link##.href := Js.string ("data:application/json;charset=utf-8," ^ encoded);
    link##setAttribute (Js.string "download") (Js.string "mosaico.json");
    link##.style##.display := Js.string "none";
    append root link;
    link##click;
    Dom.removeChild root link;
    Js._false
  );
  render ()
