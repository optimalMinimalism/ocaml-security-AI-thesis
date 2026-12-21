open Js_of_ocaml

type unit_of_measure = Gram | Kilogram | Milliliter | Liter | Piece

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

let document = Dom_html.document
let text s = document##createTextNode (Js.string s)
let append parent child = Dom.appendChild parent child
let set_text element s = element##.textContent := Js.some (Js.string s)

let unit_label = function
  | Gram -> "g"
  | Kilogram -> "kg"
  | Milliliter -> "ml"
  | Liter -> "l"
  | Piece -> "pezzi"

let in_base quantity = function
  | Kilogram | Liter -> quantity *. 1000.
  | Gram | Milliliter | Piece -> quantity

let from_base quantity = function
  | Kilogram | Liter -> quantity /. 1000.
  | Gram | Milliliter | Piece -> quantity

let format_quantity n =
  let s = Printf.sprintf "%.2f" n in
  let len = String.length s in
  if len >= 3 && String.sub s (len - 3) 3 = ".00" then
    String.sub s 0 (len - 3)
  else if len >= 1 && s.[len - 1] = '0' then
    String.sub s 0 (len - 1)
  else s

let mount root recipe =
  if recipe.servings <= 0 then invalid_arg "Le porzioni originali devono essere positive";
  List.iter (fun ingredient ->
    if not (Float.is_finite ingredient.quantity) || ingredient.quantity <= 0. then
      invalid_arg "Le quantità degli ingredienti devono essere finite e positive"
  ) recipe.ingredients;
  let ids = Hashtbl.create (List.length recipe.ingredients) in
  List.iter (fun ingredient ->
    if Hashtbl.mem ids ingredient.id then invalid_arg "Identificativo ingrediente duplicato";
    Hashtbl.add ids ingredient.id ()
  ) recipe.ingredients;
  set_text root "";
  let heading = Dom_html.createH2 document in
  set_text heading recipe.title;
  append root heading;
  let servings_label = Dom_html.createLabel document in
  append servings_label (text "Porzioni: ");
  let servings_input = Dom_html.createInput ~_type:(Js.string "number") document in
  servings_input##.min := Js.string "1";
  servings_input##.step := Js.string "1";
  servings_input##.value := Js.string (string_of_int recipe.servings);
  append servings_label servings_input;
  append root servings_label;
  let error = Dom_html.createDiv document in
  error##setAttribute (Js.string "role") (Js.string "alert");
  append root error;
  let make_select label options =
    let wrapper = Dom_html.createLabel document in
    append wrapper (text label);
    let select = Dom_html.createSelect document in
    List.iter (fun (value, caption) ->
      let option = Dom_html.createOption document in
      option##.value := Js.string value;
      set_text option caption;
      append select option
    ) options;
    append wrapper select;
    append root wrapper;
    select
  in
  let mass_select = make_select " Unità di massa: " ["original", "Unità iniziali"; "g", "Grammi"; "kg", "Chilogrammi"] in
  let volume_select = make_select " Unità di volume: " ["original", "Unità iniziali"; "ml", "Millilitri"; "l", "Litri"] in
  let remaining = Dom_html.createP document in
  remaining##setAttribute (Js.string "aria-live") (Js.string "polite");
  append root remaining;
  let list = Dom_html.createUl document in
  append root list;
  let servings = ref recipe.servings in
  let rows = List.map (fun ingredient ->
    let item = Dom_html.createLi document in
    let label = Dom_html.createLabel document in
    let checkbox = Dom_html.createInput ~_type:(Js.string "checkbox") document in
    let description = Dom_html.createSpan document in
    append label checkbox;
    append label description;
    append item label;
    append list item;
    (ingredient, checkbox, description)
  ) recipe.ingredients in
  let selected_unit original =
    match original, Js.to_string mass_select##.value, Js.to_string volume_select##.value with
    | (Gram | Kilogram), "g", _ -> Gram
    | (Gram | Kilogram), "kg", _ -> Kilogram
    | (Milliliter | Liter), _, "ml" -> Milliliter
    | (Milliliter | Liter), _, "l" -> Liter
    | _ -> original
  in
  let update () =
    let count = ref 0 in
    List.iter (fun (ingredient, checkbox, description) ->
      if not (Js.to_bool checkbox##.checked) then incr count;
      let target = selected_unit ingredient.unit_of_measure in
      let quantity = from_base (in_base ingredient.quantity ingredient.unit_of_measure) target
                     *. float_of_int !servings /. float_of_int recipe.servings in
      set_text description (" " ^ ingredient.name ^ ": " ^ format_quantity quantity ^ " " ^ unit_label target)
    ) rows;
    set_text remaining (Printf.sprintf "Ingredienti da preparare: %d" !count)
  in
  List.iter (fun (_, checkbox, _) ->
    checkbox##.onchange := Dom_html.handler (fun _ -> update (); Js._true)
  ) rows;
  servings_input##.oninput := Dom_html.handler (fun _ ->
    let value = Js.to_string servings_input##.value in
    let valid_digits = String.length value > 0 &&
      String.for_all (fun c -> c >= '0' && c <= '9') value in
    match if valid_digits then int_of_string_opt value else None with
    | Some n when n > 0 ->
        servings := n;
        set_text error "";
        servings_input##setAttribute (Js.string "aria-invalid") (Js.string "false");
        update ();
        Js._true
    | _ ->
        set_text error "Inserisci un numero intero positivo di porzioni.";
        servings_input##setAttribute (Js.string "aria-invalid") (Js.string "true");
        Js._true
  );
  mass_select##.onchange := Dom_html.handler (fun _ -> update (); Js._true);
  volume_select##.onchange := Dom_html.handler (fun _ -> update (); Js._true);
  let reset = Dom_html.createButton document in
  reset##.type_ := Js.string "button";
  set_text reset "Ripristina";
  append root reset;
  reset##.onclick := Dom_html.handler (fun _ ->
    servings := recipe.servings;
    servings_input##.value := Js.string (string_of_int recipe.servings);
    servings_input##setAttribute (Js.string "aria-invalid") (Js.string "false");
    mass_select##.value := Js.string "original";
    volume_select##.value := Js.string "original";
    List.iter (fun (_, checkbox, _) -> checkbox##.checked := Js._false) rows;
    set_text error "";
    update ();
    Js._true
  );
  update ()
