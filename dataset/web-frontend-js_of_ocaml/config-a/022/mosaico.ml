open Js_of_ocaml

let width = 16
let height = 16
let history_limit = 20

type tool = Pencil | Fill

type operation = {
  before : int array;
  after : int array;
}

let text (element : Dom_html.element Js.t) value =
  element##.innerHTML := Js.string "";
  Dom.appendChild element (Dom_html.document##createTextNode (Js.string value))

let attr element name value =
  element##setAttribute (Js.string name) (Js.string value)

let button label =
  let b = Dom_html.createButton Dom_html.document in
  attr b "type" "button";
  text (b :> Dom_html.element Js.t) label;
  b

let on_click element action =
  element##.onclick := Dom_html.handler (fun _ -> action (); Js._false)

let rec take n = function
  | _ when n <= 0 -> []
  | [] -> []
  | x :: xs -> x :: take (n - 1) xs

let mount host initial_palette =
  if Array.length initial_palette <> 8 then
    invalid_arg "Mosaico.mount: servono otto colori";
  if List.length (List.sort_uniq String.compare (Array.to_list initial_palette)) <> 8 then
    invalid_arg "Mosaico.mount: i colori devono essere distinti";
  let palette = Array.copy initial_palette in
  let cells = Array.make (width * height) 0 in
  let active = ref 0 in
  let tool = ref Pencil in
  let undo_stack : operation list ref = ref [] in
  let redo_stack : operation list ref = ref [] in
  host##.innerHTML := Js.string "";
  let editor = Dom_html.createDiv Dom_html.document in
  attr editor "class" "mosaico";
  Dom.appendChild host editor;
  let heading = Dom_html.createH2 Dom_html.document in
  text (heading :> Dom_html.element Js.t) "Mosaico 16 × 16";
  Dom.appendChild editor heading;
  let palette_bar = Dom_html.createDiv Dom_html.document in
  attr palette_bar "class" "palette";
  attr palette_bar "role" "group";
  attr palette_bar "aria-label" "Selezione del colore";
  Dom.appendChild editor palette_bar;
  let swatches = Array.mapi (fun i color ->
    let b = button (string_of_int (i + 1)) in
    attr b "class" "swatch";
    attr b "aria-label" (Printf.sprintf "Colore %d: %s" (i + 1) color);
    b##.style##.backgroundColor := Js.string color;
    Dom.appendChild palette_bar b;
    b
  ) palette in
  let toolbar = Dom_html.createDiv Dom_html.document in
  attr toolbar "class" "toolbar";
  attr toolbar "role" "group";
  attr toolbar "aria-label" "Strumenti e cronologia";
  Dom.appendChild editor toolbar;
  let pencil_button = button "Disegna" in
  let fill_button = button "Riempimento" in
  let undo_button = button "Annulla" in
  let redo_button = button "Ripeti" in
  let export_button = button "Esporta JSON" in
  List.iter (fun b -> Dom.appendChild toolbar b)
    [pencil_button; fill_button; undo_button; redo_button; export_button];
  let status = Dom_html.createDiv Dom_html.document in
  attr status "class" "status";
  attr status "aria-live" "polite";
  Dom.appendChild editor status;
  let grid = Dom_html.createDiv Dom_html.document in
  attr grid "class" "grid";
  attr grid "role" "group";
  attr grid "aria-label" "Mosaico: sedici righe e sedici colonne";
  Dom.appendChild editor grid;
  let cell_buttons = Array.init (width * height) (fun _ ->
    let b = button "" in
    attr b "class" "cell";
    Dom.appendChild grid b;
    b
  ) in
  let summary = Dom_html.createDiv Dom_html.document in
  attr summary "class" "summary";
  Dom.appendChild editor summary;
  let count_labels = Array.init 8 (fun _ ->
    let row = Dom_html.createDiv Dom_html.document in
    Dom.appendChild summary row;
    row
  ) in
  let render () =
    Array.iteri (fun i b ->
      attr b "aria-pressed" (string_of_bool (i = !active))
    ) swatches;
    attr pencil_button "aria-pressed" (string_of_bool (!tool = Pencil));
    attr fill_button "aria-pressed" (string_of_bool (!tool = Fill));
    undo_button##.disabled := Js.bool (!undo_stack = []);
    redo_button##.disabled := Js.bool (!redo_stack = []);
    let counts = Array.make 8 0 in
    Array.iteri (fun i color ->
      counts.(color) <- counts.(color) + 1;
      let b = cell_buttons.(i) in
      b##.style##.backgroundColor := Js.string palette.(color);
      attr b "aria-label"
        (Printf.sprintf "Riga %d, colonna %d, colore %d"
           (i / width + 1) (i mod width + 1) (color + 1))
    ) cells;
    Array.iteri (fun i row ->
      text (row :> Dom_html.element Js.t)
        (Printf.sprintf "%d · %s: %d celle" (i + 1) palette.(i) counts.(i))
    ) count_labels;
    text (status :> Dom_html.element Js.t)
      (Printf.sprintf "Colore %d · %s · Annullabili: %d · Ripetibili: %d"
         (!active + 1)
         (match !tool with Pencil -> "Disegna" | Fill -> "Riempimento")
         (List.length !undo_stack) (List.length !redo_stack))
  in
  let paint index =
    let source = cells.(index) in
    if source <> !active then begin
      let before = Array.copy cells in
      (match !tool with
       | Pencil -> cells.(index) <- !active
       | Fill ->
           let pending = Queue.create () in
           (* Colorare all'inserimento evita visite duplicate. *)
           let enqueue i =
             if cells.(i) = source then begin
               cells.(i) <- !active;
               Queue.add i pending
             end
           in
           enqueue index;
           while not (Queue.is_empty pending) do
             let i = Queue.take pending in
             let x = i mod width and y = i / width in
             if x > 0 then enqueue (i - 1);
             if x + 1 < width then enqueue (i + 1);
             if y > 0 then enqueue (i - width);
             if y + 1 < height then enqueue (i + width)
           done);
      let operation = { before; after = Array.copy cells } in
      undo_stack := take history_limit (operation :: !undo_stack);
      redo_stack := [];
      render ()
    end
  in
  Array.iteri (fun i b ->
    on_click b (fun () -> active := i; render ())
  ) swatches;
  Array.iteri (fun i b -> on_click b (fun () -> paint i)) cell_buttons;
  on_click pencil_button (fun () -> tool := Pencil; render ());
  on_click fill_button (fun () -> tool := Fill; render ());
  on_click undo_button (fun () ->
    match !undo_stack with
    | [] -> ()
    | operation :: rest ->
        Array.blit operation.before 0 cells 0 (Array.length cells);
        undo_stack := rest;
        redo_stack := operation :: !redo_stack;
        render ()
  );
  on_click redo_button (fun () ->
    match !redo_stack with
    | [] -> ()
    | operation :: rest ->
        Array.blit operation.after 0 cells 0 (Array.length cells);
        redo_stack := rest;
        undo_stack := take history_limit (operation :: !undo_stack);
        render ()
  );
  on_click export_button (fun () ->
    let matrix = List.init height (fun y ->
      `List (List.init width (fun x -> `Int cells.(y * width + x)))
    ) in
    let json = Yojson.Basic.pretty_to_string (`Assoc [
      "width", `Int width;
      "height", `Int height;
      "palette", `List (Array.to_list (Array.map (fun c -> `String c) palette));
      "cells", `List matrix
    ]) in
    let encoded : Js.js_string Js.t =
      Js.Unsafe.fun_call
        (Js.Unsafe.get Js.Unsafe.global "encodeURIComponent")
        [| Js.Unsafe.inject (Js.string json) |]
    in
    let a = Dom_html.createA Dom_html.document in
    attr a "href" ("data:application/json;charset=utf-8," ^ Js.to_string encoded);
    attr a "download" "mosaico.json";
    a##.style##.display := Js.string "none";
    Dom.appendChild editor a;
    let (_ : unit) = Js.Unsafe.meth_call a "click" [||] in
    Dom.removeChild editor a
  );
  render ()
