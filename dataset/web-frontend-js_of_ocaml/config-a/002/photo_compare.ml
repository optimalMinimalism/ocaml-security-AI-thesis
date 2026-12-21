open Js_of_ocaml

type photo = {
  id : int;
  title : string;
  album : string;
  thumbnail_url : string;
  full_url : string;
}

let document = Dom_html.document
let append parent child = Dom.appendChild parent child
let text parent value = append parent (document##createTextNode (Js.string value))
let clear element = element##.innerHTML := Js.string ""
let attribute element name value =
  element##setAttribute (Js.string name) (Js.string value)
let div class_name =
  let node = Dom_html.createDiv document in
  node##.className := Js.string class_name;
  node
let button label =
  let node = Dom_html.createButton document in
  attribute node "type" "button";
  text node label;
  node
let image url title =
  let node = Dom_html.createImg document in
  node##.src := Js.string url;
  node##.alt := Js.string title;
  node

let contains_ascii ~query value =
  let query = String.lowercase_ascii query in
  let value = String.lowercase_ascii value in
  let qlen = String.length query in
  let vlen = String.length value in
  let rec search offset =
    if offset + qlen > vlen then false
    else if String.sub value offset qlen = query then true
    else search (offset + 1)
  in
  search 0

let mount root photos =
  (* Gli identificativi rappresentano l'identità delle fotografie.
     In caso di duplicati viene conservata la prima occorrenza. *)
  let seen = Hashtbl.create (List.length photos) in
  let photos = List.filter (fun photo ->
    if Hashtbl.mem seen photo.id then false
    else (Hashtbl.add seen photo.id (); true)) photos in
  let albums = List.sort_uniq String.compare
      (List.map (fun photo -> photo.album) photos) in
  let left = ref None in
  let right = ref None in
  let album_filter = ref None in
  let query = ref "" in
  let notice = ref "" in
  clear root;
  let container = div "photo-compare" in
  let controls = div "filters" in
  let album_label = Dom_html.createLabel document in
  text album_label "Album ";
  let album_select = Dom_html.createSelect document in
  let add_option label =
    let option = Dom_html.createOption document in
    text option label;
    append album_select option
  in
  add_option "Tutti gli album";
  List.iter add_option albums;
  append album_label album_select;
  append controls album_label;
  let search_label = Dom_html.createLabel document in
  text search_label "Cerca nel titolo ";
  let search_input = Dom_html.createInput document in
  attribute search_input "type" "search";
  attribute search_input "placeholder" "Titolo della fotografia";
  append search_label search_input;
  append controls search_label;
  append container controls;
  let heading = Dom_html.createH2 document in
  text heading "Confronto";
  append container heading;
  let swap = button "Scambia sinistra e destra" in
  append container swap;
  let comparison = div "comparison" in
  append container comparison;
  let status = div "status" in
  attribute status "role" "status";
  attribute status "aria-live" "polite";
  append container status;
  let grid_heading = Dom_html.createH2 document in
  text grid_heading "Fotografie";
  append container grid_heading;
  let grid = div "grid" in
  append container grid;
  append root container;
  let same photo = function
    | Some selected -> selected.id = photo.id
    | None -> false
  in
  let rec render () =
    clear comparison;
    render_slot "Sinistra" left;
    render_slot "Destra" right;
    swap##.disabled := Js.bool (!left = None || !right = None);
    clear status;
    text status !notice;
    clear grid;
    let visible = List.filter (fun photo ->
      (match !album_filter with
       | None -> true
       | Some album -> photo.album = album)
      && contains_ascii ~query:!query photo.title) photos in
    if visible = [] then (
      let empty = div "empty" in
      text empty "Nessuna fotografia corrisponde ai filtri.";
      append grid empty
    ) else List.iter render_photo visible
  and render_slot name slot =
    let panel = div "slot" in
    let title = Dom_html.createH3 document in
    text title name;
    append panel title;
    (match !slot with
     | None ->
         let empty = div "empty" in
         text empty "Nessuna fotografia selezionata";
         append panel empty
     | Some photo ->
         append panel (image photo.full_url photo.title);
         let caption = div "caption" in
         text caption (photo.title ^ " — " ^ photo.album);
         append panel caption;
         let remove = button ("Rimuovi da " ^ String.lowercase_ascii name) in
         remove##.onclick := Dom_html.handler (fun _ ->
           slot := None;
           notice := "";
           render ();
           Js._true);
         append panel remove);
    append comparison panel
  and render_photo photo =
    let selected_left = same photo !left in
    let selected_right = same photo !right in
    let selected = selected_left || selected_right in
    let card = button "" in
    card##.className := Js.string (if selected then "card selected" else "card");
    attribute card "aria-pressed" (string_of_bool selected);
    append card (image photo.thumbnail_url photo.title);
    let title = div "photo-title" in
    text title photo.title;
    append card title;
    let album = div "album" in
    text album photo.album;
    append card album;
    let indicator = div "indicator" in
    text indicator (if selected_left then "Selezionata: sinistra"
                    else if selected_right then "Selezionata: destra"
                    else "Seleziona per il confronto");
    append card indicator;
    card##.onclick := Dom_html.handler (fun _ ->
      if same photo !left || same photo !right then
        notice := "Questa fotografia è già nel confronto."
      else (match !left, !right with
        | None, _ -> left := Some photo; notice := ""
        | Some _, None -> right := Some photo; notice := ""
        | Some _, Some _ ->
            notice := "Il confronto è pieno. Rimuovi una fotografia prima di selezionarne un'altra.");
      render ();
      Js._true);
    append grid card
  in
  album_select##.onchange := Dom_html.handler (fun _ ->
    let index = album_select##.selectedIndex in
    album_filter := (if index <= 0 then None else List.nth_opt albums (index - 1));
    notice := "";
    render ();
    Js._true);
  search_input##.oninput := Dom_html.handler (fun _ ->
    query := Js.to_string search_input##.value;
    notice := "";
    render ();
    Js._true);
  swap##.onclick := Dom_html.handler (fun _ ->
    (match !left, !right with
     | Some a, Some b -> left := Some b; right := Some a; notice := ""
     | _ -> ());
    render ();
    Js._true);
  render ()
