open Js_of_ocaml

type photo = {
  id : int;
  title : string;
  album : string;
  thumbnail_url : string;
  image_url : string;
}

let document = Dom_html.document

let element tag = document##createElement (Js.string tag)
let text node value = node##.textContent := Js.some (Js.string value)
let attribute node name value = node##setAttribute (Js.string name) (Js.string value)
let append parent child = Dom.appendChild parent child

let contains_ascii_case_insensitive haystack needle =
  let haystack = String.lowercase_ascii haystack in
  let needle = String.lowercase_ascii needle in
  let h = String.length haystack and n = String.length needle in
  let rec search i =
    if i + n > h then false
    else if String.sub haystack i n = needle then true
    else search (i + 1)
  in
  search 0

let mount root photos =
  (* Identifiers identify photographs throughout the component. *)
  let seen = Hashtbl.create (List.length photos) in
  List.iter
    (fun photo ->
      if Hashtbl.mem seen photo.id then
        invalid_arg "Photo_compare.mount: duplicate photo id";
      Hashtbl.add seen photo.id ())
    photos;
  root##.innerHTML := Js.string "";
  let left = ref None and right = ref None in
  let message = ref "" in
  let wrapper = element "section" in
  attribute wrapper "class" "photo-compare";
  let filters = element "div" in
  attribute filters "class" "filters";
  let album_label = element "label" in
  text album_label "Album ";
  let album_select = Dom_html.createSelect document in
  attribute album_select "aria-label" "Filtra per album";
  let all_option = Dom_html.createOption document in
  all_option##.value := Js.string "";
  text all_option "Tutti gli album";
  append album_select all_option;
  let albums = List.sort_uniq String.compare (List.map (fun p -> p.album) photos) in
  (* Index values also allow an album whose name is the empty string. *)
  List.iteri
    (fun index album ->
      let option = Dom_html.createOption document in
      option##.value := Js.string (string_of_int (index + 1));
      text option album;
      append album_select option)
    albums;
  append album_label album_select;
  append filters album_label;
  let search_label = element "label" in
  text search_label "Cerca nel titolo ";
  let search = Dom_html.createInput document in
  search##.type_ := Js.string "search";
  attribute search "aria-label" "Cerca nel titolo";
  append search_label search;
  append filters search_label;
  append wrapper filters;
  let status = element "p" in
  attribute status "role" "status";
  attribute status "aria-live" "polite";
  append wrapper status;
  let grid = element "div" in
  attribute grid "class" "grid";
  append wrapper grid;
  let heading = element "h2" in
  text heading "Confronto";
  append wrapper heading;
  let comparison = element "div" in
  attribute comparison "class" "comparison";
  append wrapper comparison;
  append root wrapper;
  let on node event callback =
    ignore (Dom_html.addEventListener node (Dom_html.Event.make event)
      (Dom_html.handler (fun _ -> callback (); Js._true)) Js._false)
  in
  let is_selected photo =
    Option.fold ~none:false ~some:(fun p -> p.id = photo.id) !left
    || Option.fold ~none:false ~some:(fun p -> p.id = photo.id) !right
  in
  let rec render () =
    text status !message;
    grid##.innerHTML := Js.string "";
    comparison##.innerHTML := Js.string "";
    let selected_album = Js.to_string album_select##.value in
    let query = Js.to_string search##.value in
    let matches_album photo =
      if selected_album = "" then true
      else
        match int_of_string_opt selected_album with
        | Some index when index > 0 ->
            (match List.nth_opt albums (index - 1) with
             | Some album -> photo.album = album
             | None -> false)
        | _ -> false
    in
    let visible = List.filter
      (fun p -> matches_album p && contains_ascii_case_insensitive p.title query)
      photos
    in
    if visible = [] then (
      let empty = element "p" in
      attribute empty "class" "empty";
      text empty "Nessuna fotografia trovata.";
      append grid empty
    );
    List.iter
      (fun photo ->
        let card = element "article" in
        attribute card "class" "photo-card";
        let image = Dom_html.createImg document in
        image##.src := Js.string photo.thumbnail_url;
        image##.alt := Js.string photo.title;
        image##.loading := Js.string "lazy";
        append card image;
        let title = element "h3" in
        text title photo.title;
        append card title;
        let indicator = element "p" in
        text indicator (if is_selected photo then "Selezionata" else "Non selezionata");
        append card indicator;
        let button = Dom_html.createButton document in
        button##.type_ := Js.string "button";
        text button (if is_selected photo then "Già selezionata" else "Seleziona");
        attribute button "aria-pressed" (if is_selected photo then "true" else "false");
        on button "click" (fun () ->
          if is_selected photo then message := "La fotografia è già selezionata."
          else if Option.is_none !left then (left := Some photo; message := "")
          else if Option.is_none !right then (right := Some photo; message := "")
          else message := "Il confronto contiene già due fotografie.";
          render ());
        append card button;
        append grid card)
      visible;
    let render_slot name slot =
      let container = element "section" in
      attribute container "class" "slot";
      let label = element "h3" in
      text label name;
      append container label;
      (match !slot with
       | None ->
           let empty = element "p" in
           text empty "Posizione vuota";
           append container empty
       | Some photo ->
           let image = Dom_html.createImg document in
           image##.src := Js.string photo.image_url;
           image##.alt := Js.string photo.title;
           append container image;
           let title = element "p" in
           text title photo.title;
           append container title;
           let remove = Dom_html.createButton document in
           remove##.type_ := Js.string "button";
           text remove "Rimuovi";
           attribute remove "aria-label" ("Rimuovi " ^ photo.title ^ " da " ^ name);
           on remove "click" (fun () -> slot := None; message := ""; render ());
           append container remove);
      append comparison container
    in
    render_slot "Sinistra" left;
    render_slot "Destra" right;
    let swap = Dom_html.createButton document in
    swap##.type_ := Js.string "button";
    text swap "Scambia sinistra e destra";
    swap##.disabled := Js.bool (Option.is_none !left || Option.is_none !right);
    on swap "click" (fun () ->
      if Option.is_some !left && Option.is_some !right then (
        let old_left = !left in
        left := !right;
        right := old_left;
        message := "";
        render ()));
    append comparison swap
  in
  on album_select "change" (fun () -> message := ""; render ());
  on search "input" (fun () -> message := ""; render ());
  render ()
