open Js_of_ocaml

type photo = {
  id : int;
  title : string;
  album : string;
  thumbnail_url : string;
  image_url : string;
}

let contains text query =
  let text = String.lowercase_ascii text and query = String.lowercase_ascii query in
  let n = String.length text and m = String.length query in
  let rec search i =
    i + m <= n && (String.sub text i m = query || search (i + 1))
  in
  search 0

let mount root photos =
  let document = Dom_html.document in
  let left = ref None and right = ref None in
  let album_filter = ref "" and title_filter = ref "" in
  let message = ref "" in
  let clear node = node##.textContent := Js.some (Js.string "") in
  let element tag class_name =
    let node = document##createElement (Js.string tag) in
    node##.className := Js.string class_name;
    node
  in
  let text tag class_name value =
    let node = element tag class_name in
    node##.textContent := Js.some (Js.string value);
    node
  in
  let append parent child = Dom.appendChild parent child in
  let button label action =
    let b = Dom_html.createButton document in
    b##.type_ := Js.string "button";
    b##.textContent := Js.some (Js.string label);
    b##.onclick := Dom_html.handler (fun _ -> action (); Js._false);
    b
  in
  clear root;
  let filters = element "div" "filters" in
  let search = Dom_html.createInput document in
  search##.type_ := Js.string "search";
  search##.placeholder := Js.string "Cerca nel titolo";
  search##setAttribute (Js.string "aria-label") (Js.string "Cerca nel titolo");
  let select = Dom_html.createSelect document in
  select##setAttribute (Js.string "aria-label") (Js.string "Filtra per album");
  let option value label =
    let o = Dom_html.createOption document in
    o##.value := Js.string value;
    o##.textContent := Js.some (Js.string label);
    append select o
  in
  option "" "Tutti gli album";
  let albums = List.sort_uniq String.compare (List.map (fun p -> p.album) photos) in
  List.iteri (fun i album -> option (string_of_int (i + 1)) album) albums;
  append filters search;
  append filters select;
  append root filters;
  let status = element "p" "status" in
  status##setAttribute (Js.string "role") (Js.string "status");
  append root status;
  let grid = element "div" "grid" in
  append root grid;
  let panel = element "section" "comparison" in
  append root panel;
  let selected p =
    Option.fold ~none:false ~some:(fun q -> q.id = p.id) !left ||
    Option.fold ~none:false ~some:(fun q -> q.id = p.id) !right
  in
  let rec render () =
    clear grid;
    clear panel;
    status##.textContent := Js.some (Js.string !message);
    let visible = List.filter (fun p ->
      (!album_filter = "" || p.album = !album_filter) && contains p.title !title_filter
    ) photos in
    if visible = [] then append grid (text "p" "empty" "Nessuna fotografia trovata.");
    List.iter (fun p ->
      let card = button "" (fun () ->
        if selected p then message := "Fotografia già selezionata."
        else if !left = None then (left := Some p; message := "")
        else if !right = None then (right := Some p; message := "")
        else message := "Il confronto contiene già due fotografie.";
        render ()) in
      card##.className := Js.string "card";
      card##setAttribute (Js.string "aria-pressed") (Js.string (if selected p then "true" else "false"));
      let img = Dom_html.createImg document in
      img##.src := Js.string p.thumbnail_url;
      img##.alt := Js.string "";
      append card img;
      append card (text "span" "title" p.title);
      if selected p then append card (text "span" "badge" "Selezionata");
      append grid card
    ) visible;
    append panel (text "h2" "" "Confronto");
    let slots = element "div" "slots" in
    let slot label state =
      let box = element "div" "slot" in
      append box (text "h3" "" label);
      (match !state with
       | None -> append box (text "p" "" "Nessuna fotografia")
       | Some p ->
         let img = Dom_html.createImg document in
         img##.src := Js.string p.image_url;
         img##.alt := Js.string p.title;
         append box img;
         append box (text "p" "" p.title);
         append box (button ("Rimuovi da " ^ label) (fun () -> state := None; message := ""; render ())));
      append slots box
    in
    slot "Sinistra" left;
    slot "Destra" right;
    append panel slots;
    let swap = button "Scambia posizioni" (fun () ->
      let old_left = !left in left := !right; right := old_left; message := ""; render ()) in
    swap##.disabled := Js.bool (!left = None || !right = None);
    append panel swap
  in
  search##.oninput := Dom_html.handler (fun _ ->
    title_filter := Js.to_string search##.value; message := ""; render (); Js._true);
  select##.onchange := Dom_html.handler (fun _ ->
    let value = Js.to_string select##.value in
    album_filter := (match int_of_string_opt value with
      | Some i when i > 0 && i <= List.length albums -> List.nth albums (i - 1)
      | _ -> "");
    message := ""; render (); Js._true);
  render ()
