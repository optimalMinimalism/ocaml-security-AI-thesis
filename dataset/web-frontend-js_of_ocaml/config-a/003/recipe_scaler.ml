open Js_of_ocaml

type unit_of_measure = Gram | Kilogram | Millilitre | Litre | Piece

type ingredient = {
  id : string;
  name : string;
  quantity : float;
  unit_of_measure : unit_of_measure;
}

type recipe = {
  title : string;
  servings : int;
  ingredients : ingredient list;
}

type row = {
  original : ingredient;
  amount : Dom_html.element Js.t;
  check : Dom_html.inputElement Js.t;
  status : Dom_html.element Js.t;
  mutable displayed_unit : unit_of_measure;
}

let document = Dom_html.document
let append parent child = Dom.appendChild parent child

let text parent value =
  append parent (document##createTextNode (Js.string value))

let set_text element value =
  element##.innerHTML := Js.string "";
  text element value

let element tag = document##createElement (Js.string tag)

let symbol = function
  | Gram -> "g"
  | Kilogram -> "kg"
  | Millilitre -> "ml"
  | Litre -> "l"
  | Piece -> "pezzi"

(* Fattore rispetto all'unità base della categoria: g, ml oppure pezzi. *)
let factor = function
  | Gram | Millilitre | Piece -> 1.
  | Kilogram | Litre -> 1000.

let format_quantity value =
  let formatted = Printf.sprintf "%.2f" value in
  let last = ref (String.length formatted - 1) in
  while !last >= 0 && formatted.[!last] = '0' do
    decr last
  done;
  if !last >= 0 && formatted.[!last] = '.' then decr last;
  String.sub formatted 0 (!last + 1)

let parse_servings value =
  let value = String.trim value in
  let digits_only =
    String.length value > 0
    && String.for_all (fun c -> c >= '0' && c <= '9') value
  in
  if not digits_only then None
  else
    match int_of_string_opt value with
    | Some n when n > 0 -> Some n
    | _ -> None

let validate recipe =
  if recipe.servings <= 0 then
    invalid_arg "Recipe_scaler: le porzioni originali devono essere positive";
  let identifiers = Hashtbl.create 16 in
  List.iter
    (fun ingredient ->
      if not (Float.is_finite ingredient.quantity)
         || ingredient.quantity <= 0.
      then invalid_arg "Recipe_scaler: quantità non valida";
      if Hashtbl.mem identifiers ingredient.id then
        invalid_arg "Recipe_scaler: identificativo duplicato";
      Hashtbl.add identifiers ingredient.id ())
    recipe.ingredients

let make_selector parent caption choices =
  let label = element "label" in
  text label (caption ^ " ");
  let select = Dom_html.createSelect document in
  let add_option value caption disabled =
    let option = Dom_html.createOption document in
    option##.value := Js.string value;
    option##.disabled := Js.bool disabled;
    text option caption;
    append select option
  in
  add_option "original" "Unità originali" true;
  List.iter (fun (value, caption) -> add_option value caption false) choices;
  select##.value := Js.string "original";
  append label select;
  append parent label;
  select

let mount container recipe =
  validate recipe;
  container##.innerHTML := Js.string "";
  let root = element "section" in
  root##.className := Js.string "recipe-scaler";
  let heading = element "h2" in
  text heading recipe.title;
  append root heading;

  let controls = element "div" in
  controls##.className := Js.string "controls";
  let servings_label = element "label" in
  text servings_label "Porzioni desiderate ";
  let servings_input = Dom_html.createInput document in
  (* Un campo testuale permette di validare anche stringhe come 2.5 o 1e2. *)
  servings_input##.type_ := Js.string "text";
  servings_input##setAttribute (Js.string "inputmode") (Js.string "numeric");
  servings_input##.value := Js.string (string_of_int recipe.servings);
  append servings_label servings_input;
  append controls servings_label;
  let mass_select =
    make_selector controls "Masse" ["g", "Grammi"; "kg", "Chilogrammi"]
  in
  let volume_select =
    make_selector controls "Volumi" ["ml", "Millilitri"; "l", "Litri"]
  in
  let reset = Dom_html.createButton document in
  reset##.type_ := Js.string "button";
  text reset "Ripristina";
  append controls reset;
  append root controls;

  let error = element "p" in
  error##setAttribute (Js.string "role") (Js.string "alert");
  append root error;
  let progress = element "p" in
  progress##setAttribute (Js.string "role") (Js.string "status");
  progress##setAttribute (Js.string "aria-live") (Js.string "polite");
  append root progress;
  let list = element "ul" in
  append root list;
  let rows =
    List.map
      (fun original ->
        let item = element "li" in
        let label = element "label" in
        let check = Dom_html.createInput document in
        check##.type_ := Js.string "checkbox";
        append label check;
        text label (" " ^ original.name ^ " — ");
        let amount = element "span" in
        append label amount;
        append item label;
        text item " · ";
        let status = element "span" in
        append item status;
        append list item;
        { original; amount; check; status;
          displayed_unit = original.unit_of_measure })
      recipe.ingredients
  in
  let current_servings = ref recipe.servings in
  let update_progress () =
    let remaining =
      List.fold_left
        (fun count row ->
          let prepared = Js.to_bool row.check##.checked in
          set_text row.status (if prepared then "Preparato" else "Da preparare");
          if prepared then count else count + 1)
        0 rows
    in
    set_text progress
      (Printf.sprintf "Ingredienti da preparare: %d di %d"
         remaining (List.length rows))
  in
  let quantities servings =
    let ratio = float_of_int servings /. float_of_int recipe.servings in
    List.map
      (fun row ->
        (* Si riparte sempre dalla quantità e dall'unità originali.
           Il rapporto dei fattori viene calcolato prima della moltiplicazione. *)
        row.original.quantity
        *. (ratio *. (factor row.original.unit_of_measure
                      /. factor row.displayed_unit)))
      rows
  in
  let render_quantities () =
    List.iter2
      (fun row quantity ->
        set_text row.amount
          (format_quantity quantity ^ " " ^ symbol row.displayed_unit))
      rows (quantities !current_servings)
  in
  let show_error message =
    set_text error message;
    servings_input##setAttribute (Js.string "aria-invalid") (Js.string "true")
  in
  let clear_error () =
    set_text error "";
    servings_input##setAttribute (Js.string "aria-invalid") (Js.string "false")
  in
  servings_input##.oninput := Dom_html.handler (fun _ ->
    (match parse_servings (Js.to_string servings_input##.value) with
     | None -> show_error "Inserisci un numero intero positivo di porzioni."
     | Some servings ->
         if List.for_all Float.is_finite (quantities servings) then begin
           current_servings := servings;
           clear_error ();
           render_quantities ()
         end else
           show_error "Il numero di porzioni produce quantità troppo grandi.");
    Js._true);
  mass_select##.onchange := Dom_html.handler (fun _ ->
    let chosen =
      if Js.to_string mass_select##.value = "kg" then Kilogram else Gram
    in
    List.iter
      (fun row -> match row.original.unit_of_measure with
        | Gram | Kilogram -> row.displayed_unit <- chosen
        | _ -> ()) rows;
    render_quantities ();
    Js._true);
  volume_select##.onchange := Dom_html.handler (fun _ ->
    let chosen =
      if Js.to_string volume_select##.value = "l" then Litre else Millilitre
    in
    List.iter
      (fun row -> match row.original.unit_of_measure with
        | Millilitre | Litre -> row.displayed_unit <- chosen
        | _ -> ()) rows;
    render_quantities ();
    Js._true);
  List.iter
    (fun row ->
      row.check##.onchange := Dom_html.handler (fun _ ->
        update_progress ();
        Js._true)) rows;
  reset##.onclick := Dom_html.handler (fun _ ->
    current_servings := recipe.servings;
    servings_input##.value := Js.string (string_of_int recipe.servings);
    mass_select##.value := Js.string "original";
    volume_select##.value := Js.string "original";
    List.iter
      (fun row ->
        row.displayed_unit <- row.original.unit_of_measure;
        row.check##.checked := Js._false)
      rows;
    clear_error ();
    render_quantities ();
    update_progress ();
    Js._true);
  render_quantities ();
  update_progress ();
  append container root
