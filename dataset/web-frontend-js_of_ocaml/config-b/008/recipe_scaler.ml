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
  original_servings : int;
  ingredients : ingredient list;
}

let text s = Js.Unsafe.inject (Js.string s)
let prop obj name value = Js.Unsafe.set obj name value
let get_string obj name = Js.to_string (Js.Unsafe.get obj name)
let get_bool obj name = Js.to_bool (Js.Unsafe.get obj name)
let call obj name args = Js.Unsafe.meth_call obj name args
let document = Dom_html.document

let element tag =
  call document "createElement" [| text tag |]

let append parent child =
  ignore (call parent "appendChild" [| Js.Unsafe.inject child |])

let set_text node s = prop node "textContent" (Js.string s)
let set_attr node name value =
  ignore (call node "setAttribute" [| text name; text value |])

let on node event f =
  let callback = Js.wrap_callback (fun _ -> f ()) in
  ignore (call node "addEventListener" [| text event; Js.Unsafe.inject callback |])

let label_of_unit = function
  | Gram -> "g"
  | Kilogram -> "kg"
  | Milliliter -> "ml"
  | Liter -> "l"
  | Piece -> "pezzi"

let category = function
  | Gram | Kilogram -> `Mass
  | Milliliter | Liter -> `Volume
  | Piece -> `Piece

let factor = function
  | Gram | Milliliter | Piece -> 1.
  | Kilogram | Liter -> 1000.

let formatted_quantity value =
  let s = Printf.sprintf "%.2f" value in
  match String.index_opt s '.' with
  | None -> s
  | Some dot ->
      let last = ref (String.length s - 1) in
      while !last > dot && s.[!last] = '0' do decr last done;
      if !last = dot then decr last;
      String.sub s 0 (!last + 1)

let positive_integer s =
  let n = String.length s in
  if n = 0 then None
  else if not (String.for_all (fun c -> c >= '0' && c <= '9') s) then None
  else match int_of_string_opt s with
    | Some value when value > 0 -> Some value
    | _ -> None

let validate recipe =
  if recipe.original_servings <= 0 then invalid_arg "original_servings must be positive";
  let ids = Hashtbl.create (List.length recipe.ingredients) in
  List.iter (fun ingredient ->
    if Hashtbl.mem ids ingredient.id then invalid_arg "ingredient identifiers must be unique";
    Hashtbl.add ids ingredient.id ();
    if ingredient.quantity <= 0. || not (Float.is_finite ingredient.quantity) then
      invalid_arg "ingredient quantities must be positive and finite"
  ) recipe.ingredients

let mount root recipe =
  validate recipe;
  set_text root "";
  let heading = element "h2" in
  set_text heading recipe.title;
  append root heading;

  let servings_label = element "label" in
  set_text servings_label "Porzioni desiderate: ";
  let servings_input = element "input" in
  prop servings_input "type" (Js.string "number");
  prop servings_input "min" (Js.string "1");
  prop servings_input "step" (Js.string "1");
  prop servings_input "value" (Js.string (string_of_int recipe.original_servings));
  append servings_label servings_input;
  append root servings_label;

  let error = element "p" in
  set_attr error "role" "alert";
  append root error;

  let make_selector title options =
    let label = element "label" in
    set_text label (title ^ ": ");
    let select = element "select" in
    List.iter (fun (value, caption) ->
      let option = element "option" in
      prop option "value" (Js.string value);
      set_text option caption;
      append select option
    ) options;
    append label select;
    append root label;
    select
  in
  let mass_select = make_selector "Unità di massa"
    ["original", "Unità originali"; "g", "Grammi"; "kg", "Chilogrammi"] in
  let volume_select = make_selector "Unità di volume"
    ["original", "Unità originali"; "ml", "Millilitri"; "l", "Litri"] in
  let list = element "ul" in
  append root list;
  let remaining = element "p" in
  set_attr remaining "aria-live" "polite";
  append root remaining;
  let reset = element "button" in
  prop reset "type" (Js.string "button");
  set_text reset "Ripristina";
  append root reset;

  let servings = ref recipe.original_servings in
  let rows = List.map (fun ingredient ->
    let row = element "li" in
    let label = element "label" in
    let checkbox = element "input" in
    prop checkbox "type" (Js.string "checkbox");
    let description = element "span" in
    append label checkbox;
    append label description;
    append row label;
    append list row;
    (ingredient, checkbox, description)
  ) recipe.ingredients in

  let selected_unit ingredient =
    match category ingredient.unit_of_measure with
    | `Piece -> Piece
    | `Mass ->
        (match get_string mass_select "value" with
         | "g" -> Gram | "kg" -> Kilogram | _ -> ingredient.unit_of_measure)
    | `Volume ->
        (match get_string volume_select "value" with
         | "ml" -> Milliliter | "l" -> Liter | _ -> ingredient.unit_of_measure)
  in
  let update_remaining () =
    let count = List.fold_left (fun count (_, checkbox, _) ->
      if get_bool checkbox "checked" then count else count + 1
    ) 0 rows in
    set_text remaining (Printf.sprintf "Ingredienti da preparare: %d" count)
  in
  let render_quantities () =
    List.iter (fun (ingredient, _, description) ->
      let unit = selected_unit ingredient in
      let quantity = ingredient.quantity *. (float_of_int !servings /. float_of_int recipe.original_servings)
                     *. (factor ingredient.unit_of_measure /. factor unit) in
      set_text description
        (Printf.sprintf " %s: %s %s" ingredient.name (formatted_quantity quantity) (label_of_unit unit))
    ) rows
  in
  List.iter (fun (_, checkbox, _) -> on checkbox "change" update_remaining) rows;
  on servings_input "input" (fun () ->
    match positive_integer (get_string servings_input "value") with
    | None ->
        set_text error "Inserisci un numero intero positivo di porzioni.";
        set_attr servings_input "aria-invalid" "true"
    | Some value ->
        servings := value;
        set_text error "";
        set_attr servings_input "aria-invalid" "false";
        render_quantities ()
  );
  on mass_select "change" render_quantities;
  on volume_select "change" render_quantities;
  on reset "click" (fun () ->
    servings := recipe.original_servings;
    prop servings_input "value" (Js.string (string_of_int recipe.original_servings));
    set_attr servings_input "aria-invalid" "false";
    set_text error "";
    prop mass_select "value" (Js.string "original");
    prop volume_select "value" (Js.string "original");
    List.iter (fun (_, checkbox, _) -> prop checkbox "checked" Js._false) rows;
    render_quantities ();
    update_remaining ()
  );
  render_quantities ();
  update_remaining ()
