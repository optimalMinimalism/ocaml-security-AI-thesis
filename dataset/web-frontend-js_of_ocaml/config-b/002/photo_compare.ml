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
let attr element name value =
  element##setAttribute (Js.string name) (Js.string value)
let element tag = document##createElement (Js.string tag)
let clear node =
  let rec loop () =
    match Js.Opt.to_option node##.firstChild with
    | None -> ()
    | Some child -> Dom.removeChild node child; loop ()
  in
  loop ()
let labeled tag value =
  let node = element tag in
  text node value;
  node
let button caption action =
  let node = Dom_html.createButton document in
  node##.type_ := Js.string "button";
  text node caption;
  node##.onclick := Dom_html.handler (fun _ -> action (); Js._false);
  node
let image url description =
  let node = Dom_html.createImg document in
  node##.src := Js.string url;
  node##.alt := Js.string description;
  node
let contains haystack needle =
  let h = String.lowercase_ascii haystack in
  let n = String.lowercase_ascii needle in
  let lh = String.length h and ln = String.length n in
  let rec loop i =
    i + ln <= lh && (String.sub h i ln = n || loop (i + 1))
  in
  loop 0

let mount root photos =
  let ids = Hashtbl.create (List.length photos) in
  List.iter (fun p ->
    if Hashtbl.mem ids p.id then
      invalid_arg "Photo_compare.mount: identificativo duplicato";
    Hashtbl.add ids p.id ()) photos;
  let left = ref None and right = ref None in
  let query = ref "" and album = ref None in
  clear root;
  let component = element "section" in
  attr component "class" "photo-compare";
  attr component "aria-label" "Selezione e confronto fotografie";
  append root component;
  append component (labeled "h2" "Scegli le fotografie da confrontare");
  let filters = element "div" in
  attr filters "class" "filters";
  append component filters;
  let search_label = element "label" in
  text search_label "Titolo ";
  let search = Dom_html.createInput document in
  search##.type_ := Js.string "search";
  attr search "placeholder" "Cerca nel titolo";
  append search_label search;
  append filters search_label;
  let album_label = element "label" in
  text album_label "Album ";
  let album_select = Dom_html.createSelect document in
  let add_option value caption =
    let option = element "option" in
    attr option "value" value;
    text option caption;
    append album_select option
  in
  add_option "" "Tutti gli album";
  let albums = List.sort_uniq String.compare (List.map (fun p -> p.album) photos) in
  (* Valori numerici distinti dall'opzione Tutti, anche per album vuoti. *)
  List.iteri (fun i name ->
    add_option (string_of_int i) (if name = "" then "(senza nome)" else name)) albums;
  append album_label album_select;
  append filters album_label;
  let message = element "p" in
  attr message "role" "status";
  attr message "aria-live" "polite";
  append component message;
  let grid = element "div" in
  attr grid "class" "photo-grid";
  attr grid "aria-label" "Fotografie disponibili";
  append component grid;
  let comparison = element "section" in
  attr comparison "aria-label" "Confronto";
  append component comparison;
  let announce value = clear message; text message value in
  let selected position p =
    match !position with Some current -> current.id = p.id | None -> false
  in
  let rec render () =
    clear grid;
    let visible = List.filter (fun p ->
      (match !album with None -> true | Some name -> p.album = name)
      && contains p.title !query) photos in
    if visible = [] then
      append grid (labeled "p" "Nessuna fotografia corrisponde ai filtri.");
    List.iter (fun p ->
      let is_left = selected left p and is_right = selected right p in
      let caption =
        if is_left then "Selezionata: sinistra"
        else if is_right then "Selezionata: destra"
        else "Seleziona"
      in
      let card = button "" (fun () -> choose p) in
      attr card "class" "photo-card";
      attr card "aria-pressed" (string_of_bool (is_left || is_right));
      append card (image p.thumbnail_url "");
      append card (labeled "strong" p.title);
      append card (labeled "span" p.album);
      append card (labeled "span" caption);
      append grid card) visible;
    clear comparison;
    append comparison (labeled "h2" "Confronto");
    let positions = element "div" in
    attr positions "class" "positions";
    let slot name position =
      let container = element "section" in
      attr container "aria-label" name;
      append container (labeled "h3" name);
      (match !position with
       | None -> append container (labeled "p" "Nessuna fotografia selezionata.")
       | Some p ->
           append container (image p.full_url p.title);
           append container (labeled "h4" p.title);
           append container (labeled "p" p.album);
           append container (button ("Rimuovi da " ^ String.lowercase_ascii name)
             (fun () ->
               position := None;
               announce ("Fotografia rimossa da " ^ String.lowercase_ascii name ^ ".");
               render ())));
      append positions container
    in
    slot "Sinistra" left;
    slot "Destra" right;
    append comparison positions;
    let swap = button "Scambia sinistra e destra" (fun () ->
      match !left, !right with
      | Some l, Some r ->
          left := Some r;
          right := Some l;
          announce "Posizioni scambiate.";
          render ()
      | _ -> ()) in
    swap##.disabled := Js.bool (!left = None || !right = None);
    append comparison swap
  and choose p =
    if selected left p || selected right p then
      announce "Questa fotografia è già selezionata."
    else match !left, !right with
      | None, _ ->
          left := Some p;
          announce "Fotografia aggiunta a sinistra.";
          render ()
      | Some _, None ->
          right := Some p;
          announce "Fotografia aggiunta a destra.";
          render ()
      | Some _, Some _ ->
          announce "Il confronto è pieno: rimuovi una fotografia prima di selezionarne un'altra."
  in
  search##.oninput := Dom_html.handler (fun _ ->
    query := Js.to_string search##.value;
    announce "";
    render ();
    Js._true);
  album_select##.onchange := Dom_html.handler (fun _ ->
    let value = Js.to_string album_select##.value in
    album := (if value = "" then None else Some (List.nth albums (int_of_string value)));
    announce "";
    render ();
    Js._true);
  render ()
