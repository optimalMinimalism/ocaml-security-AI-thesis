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
  original_servings : int;
  ingredients : ingredient list;
}

let document = Dom_html.document
let append parent child = Dom.appendChild parent child

let rec clear node =
  match Js.Opt.to_option node##.firstChild with
  | None -> ()
  | Some child -> Dom.removeChild node child; clear node

let text node value =
  clear node;
  append node (document##createTextNode (Js.string value))

let attribute element name value =
  element##setAttribute (Js.string name) (Js.string value)

let on element event callback =
  ignore (Dom_html.addEventListener element (Dom_html.Event.make event)
    (Dom_html.handler (fun _ -> callback (); Js._true)) Js._false)

let symbol = function
  | Gram -> "g"
  | Kilogram -> "kg"
  | Millilitre -> "ml"
  | Litre -> "l"
  | Piece -> "pz"

let category = function
  | Gram | Kilogram -> `Mass
  | Millilitre | Litre -> `Volume
  | Piece -> `Pieces

let conversion source target =
  match source, target with
  | Gram, Kilogram | Millilitre, Litre -> 0.001
  | Kilogram, Gram | Litre, Millilitre -> 1000.
  | _ when source = target -> 1.
  | _ -> invalid_arg "Conversione fra categorie incompatibili"

let finite x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

let format_quantity value =
  let s = Printf.sprintf "%.2f" value in
  let last = ref (String.length s - 1) in
  while !last >= 0 && s.[!last] = '0' do decr last done;
  if !last >= 0 && s.[!last] = '.' then decr last;
  String.sub s 0 (!last + 1)

let positive_integer raw =
  let s = String.trim raw in
  if s = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') s)
  then None
  else match int_of_string_opt s with
    | Some n when n > 0 -> Some n
    | _ -> None

let validate recipe =
  if recipe.original_servings <= 0 then
    invalid_arg "Le porzioni originali devono essere positive";
  let ids = Hashtbl.create 16 in
  List.iter (fun ingredient ->
    if ingredient.id = "" || Hashtbl.mem ids ingredient.id then
      invalid_arg "Gli identificativi devono essere non vuoti e univoci";
    Hashtbl.add ids ingredient.id ();
    if not (finite ingredient.quantity) || ingredient.quantity <= 0. then
      invalid_arg "Le quantità devono essere finite e positive"
  ) recipe.ingredients

let mount container recipe =
  validate recipe;
  clear container;
  let root = Dom_html.createDiv document in
  root##.className := Js.string "recipe-scaler";
  append container root;
  let heading = Dom_html.createH2 document in
  text heading recipe.title;
  append root heading;

  let controls = Dom_html.createDiv document in
  controls##.className := Js.string "controls";
  append root controls;
  let servings_label = Dom_html.createLabel document in
  text servings_label "Porzioni desiderate ";
  let servings_input = Dom_html.createInput document in
  servings_input##. _type := Js.string "text";
  attribute servings_input "inputmode" "numeric";
  attribute servings_input "autocomplete" "off";
  servings_input##.value := Js.string (string_of_int recipe.original_servings);
  append servings_label servings_input;
  append controls servings_label;

  let make_selector caption choices =
    let label = Dom_html.createLabel document in
    text label (caption ^ " ");
    let select = Dom_html.createSelect document in
    List.iter (fun (value, caption) ->
      let option = Dom_html.createOption document in
      option##.value := Js.string value;
      text option caption;
      append select option
    ) choices;
    select##.value := Js.string "";
    append label select;
    append controls label;
    select
  in
  let mass_select = make_selector "Masse"
    ["", "Unità originali"; "g", "Grammi"; "kg", "Chilogrammi"] in
  let volume_select = make_selector "Volumi"
    ["", "Unità originali"; "ml", "Millilitri"; "l", "Litri"] in
  let reset = Dom_html.createButton document in
  reset##. _type := Js.string "button";
  text reset "Ripristina tutto";
  append controls reset;

  let error = Dom_html.createP document in
  error##.className := Js.string "error";
  attribute error "role" "alert";
  append root error;
  let calculation_status = Dom_html.createP document in
  attribute calculation_status "aria-live" "polite";
  append root calculation_status;
  let progress = Dom_html.createP document in
  attribute progress "role" "status";
  append root progress;
  let list = Dom_html.createUl document in
  append root list;
  let rows = List.map (fun ingredient ->
    let item = Dom_html.createLi document in
    attribute item "data-ingredient-id" ingredient.id;
    let label = Dom_html.createLabel document in
    let checkbox = Dom_html.createInput document in
    checkbox##. _type := Js.string "checkbox";
    append label checkbox;
    let name = Dom_html.createSpan document in
    text name (" " ^ ingredient.name ^ " — ");
    append label name;
    let amount = Dom_html.createSpan document in
    append label amount;
    append item label;
    let state = Dom_html.createSpan document in
    state##.className := Js.string "preparation-state";
    append item state;
    append list item;
    (ingredient, ref ingredient.unit_of_measure, item, checkbox, amount, state)
  ) recipe.ingredients in
  let servings = ref recipe.original_servings in
  let scaled ingredient unit target_servings =
    let ratio = float_of_int target_servings /. float_of_int recipe.original_servings in
    (* Always start from the immutable original quantity. *)
    let factor = ratio *. conversion ingredient.unit_of_measure unit in
    let result = ingredient.quantity *. factor in
    (* A smaller factor first avoids avoidable intermediate overflow. *)
    if finite result then Some result else None
  in
  let render_quantities () =
    List.iter (fun (ingredient, unit, _, _, amount, _) ->
      match scaled ingredient !unit !servings with
      | Some value -> text amount (format_quantity value ^ " " ^ symbol !unit)
      | None -> assert false
    ) rows;
    text calculation_status ("Dosi calcolate per " ^ string_of_int !servings ^ " porzioni.")
  in
  let render_progress () =
    let remaining = ref 0 in
    List.iter (fun (_, _, item, checkbox, _, state) ->
      let prepared = Js.to_bool checkbox##.checked in
      if not prepared then incr remaining;
      item##.className := Js.string (if prepared then "prepared" else "pending");
      text state (if prepared then " — preparato" else " — da preparare")
    ) rows;
    text progress (Printf.sprintf "Ingredienti rimanenti: %d di %d"
      !remaining (List.length rows))
  in
  let show_error message =
    text error message;
    attribute servings_input "aria-invalid" "true"
  in
  let clear_error () =
    text error "";
    attribute servings_input "aria-invalid" "false"
  in
  on servings_input "input" (fun () ->
    match positive_integer (Js.to_string servings_input##.value) with
    | None -> show_error "Inserisci un numero intero positivo rappresentabile. Restano valide le ultime dosi calcolate."
    | Some target ->
        if List.for_all (fun (ingredient, unit, _, _, _, _) ->
          Option.is_some (scaled ingredient !unit target)) rows then begin
          servings := target;
          clear_error ();
          render_quantities ()
        end else
          show_error "Quantità troppo grandi: restano valide le ultime dosi calcolate."
  );
  let attach_selector select selected_category decode =
    on select "change" (fun () ->
      let chosen = decode (Js.to_string select##.value) in
      let proposed ingredient current =
        if category ingredient.unit_of_measure = selected_category then
          Option.value chosen ~default:ingredient.unit_of_measure
        else current
      in
      if List.for_all (fun (ingredient, unit, _, _, _, _) ->
        Option.is_some (scaled ingredient (proposed ingredient !unit) !servings)) rows
      then begin
        List.iter (fun (ingredient, unit, _, _, _, _) ->
          unit := proposed ingredient !unit) rows;
        render_quantities ()
      end else begin
        (* Revert the selector without changing the last available calculation. *)
        select##.value := Js.string "";
        text error "Conversione non rappresentabile: restano valide le ultime dosi calcolate."
      end
    )
  in
  attach_selector mass_select `Mass (function
    | "g" -> Some Gram | "kg" -> Some Kilogram | _ -> None);
  attach_selector volume_select `Volume (function
    | "ml" -> Some Millilitre | "l" -> Some Litre | _ -> None);
  List.iter (fun (_, _, _, checkbox, _, _) ->
    on checkbox "change" render_progress) rows;
  on reset "click" (fun () ->
    servings := recipe.original_servings;
    servings_input##.value := Js.string (string_of_int !servings);
    mass_select##.value := Js.string "";
    volume_select##.value := Js.string "";
    List.iter (fun (ingredient, unit, _, checkbox, _, _) ->
      unit := ingredient.unit_of_measure;
      checkbox##.checked := Js._false) rows;
    clear_error ();
    render_quantities ();
    render_progress ()
  );
  render_quantities ();
  render_progress ()
