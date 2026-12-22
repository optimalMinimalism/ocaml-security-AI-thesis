type episode = {
  id : string;
  title : string;
  duration : int;
  link : string option;
}

type podcast = {
  id : string;
  title : string;
  description : string option;
  episodes : episode list;
}

type catalog = podcast list

exception Invalid of string

let fail fmt = Printf.ksprintf (fun s -> raise (Invalid s)) fmt

let protect f =
  try Ok (f ()) with
  | Invalid message -> Error message
  | Xmlm.Error ((line, column), error) ->
      Error (Printf.sprintf "XML non valido alla riga %d, colonna %d: %s"
               line column (Xmlm.error_message error))
  | Invalid_argument message -> Error ("Dati XML non validi: " ^ message)

(* Xmlm usa nomi espansi: solo i nomi senza namespace appartengono
   al formato del catalogo. *)
let named name (uri, local) = uri = "" && local = name

type node =
  | Text of string
  | Element of Xmlm.name * Xmlm.attribute list * node list

let document source =
  let input = Xmlm.make_input ~strip:false (`String (0, source)) in
  let rec element (name, attributes) =
    let rec children acc =
      match Xmlm.input input with
      | `Data value -> children (Text value :: acc)
      | `El_start tag -> children (element tag :: acc)
      | `El_end -> Element (name, attributes, List.rev acc)
      | `Dtd _ -> fail "Declaration DTD inattesa"
    in
    children []
  in
  let first = Xmlm.input input in
  let root =
    match first with
    | `Dtd _ ->
        (match Xmlm.input input with
         | `El_start tag -> element tag
         | _ -> fail "Elemento radice catalog assente")
    | `El_start tag -> element tag
    | _ -> fail "Elemento radice catalog assente"
  in
  if not (Xmlm.eoi input) then fail "Contenuto dopo l'elemento radice";
  root

let whitespace s =
  let rec loop i =
    i = String.length s ||
    (match s.[i] with
     | ' ' | '\t' | '\r' | '\n' -> loop (i + 1)
     | _ -> false)
  in
  loop 0

let iter_elements context f children =
  List.iter
    (function
      | Element (name, attributes, children) -> f name attributes children
      | Text s when whitespace s -> ()
      | Text _ -> fail "%s: testo inatteso fuori dai campi testuali" context)
    children

let text context children =
  let buffer = Buffer.create 32 in
  List.iter
    (function
      | Text s -> Buffer.add_string buffer s
      | Element _ -> fail "%s: sono ammessi solo contenuti testuali" context)
    children;
  Buffer.contents buffer

let required context name = function
  | Some value -> value
  | None -> fail "%s: elemento obbligatorio %s assente" context name

let set context name field value =
  match !field with
  | Some _ -> fail "%s: elemento %s ripetuto" context name
  | None -> field := Some value

let identifier context attributes =
  match List.find_opt (fun (name, _) -> named "id" name) attributes with
  | Some (_, value) -> value
  | None -> fail "%s: attributo obbligatorio id assente" context

let unique seen context id =
  if Hashtbl.mem seen id then
    fail "%s: identificativo duplicato %S" context id;
  Hashtbl.add seen id ()

let parse_duration context value =
  let bad () = fail "%s: durata non conforme %S; atteso HH:MM:SS" context value in
  let n = String.length value in
  if n < 8 then bad ();
  let hours_end = n - 6 in
  if value.[hours_end] <> ':' || value.[n - 3] <> ':' then bad ();
  let digit i =
    let c = value.[i] in
    if c < '0' || c > '9' then bad ();
    Char.code c - Char.code '0'
  in
  let hours = ref 0 in
  for i = 0 to hours_end - 1 do
    let d = digit i in
    if !hours > (max_int - d) / 10 then
      fail "%s: durata fuori dall'intervallo degli interi OCaml" context;
    hours := !hours * 10 + d
  done;
  let minutes = digit (n - 5) * 10 + digit (n - 4) in
  let seconds = digit (n - 2) * 10 + digit (n - 1) in
  if minutes > 59 || seconds > 59 then bad ();
  let remainder = minutes * 60 + seconds in
  if !hours > (max_int - remainder) / 3600 then
    fail "%s: durata fuori dall'intervallo degli interi OCaml" context;
  !hours * 3600 + remainder

let read_episode podcast_context attributes children : episode =
  let id = identifier (podcast_context ^ "/episode") attributes in
  let context = Printf.sprintf "%s/episode[%S]" podcast_context id in
  let title = ref None and duration = ref None and link = ref None in
  iter_elements context
    (fun name _ children ->
      if named "title" name then
        set context "title" title (text (context ^ "/title") children)
      else if named "duration" name then
        set context "duration" duration (text (context ^ "/duration") children)
      else if named "link" name then
        set context "link" link (text (context ^ "/link") children))
    children;
  let title = required context "title" !title in
  let duration = parse_duration context (required context "duration" !duration) in
  { id; title; duration; link = !link }

let read_podcast attributes children : podcast =
  let id = identifier "catalog/podcast" attributes in
  let context = Printf.sprintf "catalog/podcast[%S]" id in
  let title = ref None and description = ref None in
  let episodes = ref [] in
  let seen = Hashtbl.create 16 in
  iter_elements context
    (fun name attributes children ->
      if named "title" name then
        set context "title" title (text (context ^ "/title") children)
      else if named "description" name then
        set context "description" description
          (text (context ^ "/description") children)
      else if named "episode" name then begin
        let episode = read_episode context attributes children in
        unique seen (context ^ "/episode") episode.id;
        episodes := episode :: !episodes
      end)
    children;
  { id; title = required context "title" !title;
    description = !description; episodes = List.rev !episodes }

let decode source =
  protect (fun () ->
    match document source with
    | Element (name, _, children) when named "catalog" name ->
        let podcasts = ref [] in
        let seen = Hashtbl.create 16 in
        iter_elements "catalog"
          (fun name attributes children ->
            if named "podcast" name then begin
              let podcast = read_podcast attributes children in
              unique seen "catalog/podcast" podcast.id;
              podcasts := podcast :: !podcasts
            end)
          children;
        List.rev !podcasts
    | _ -> fail "L'elemento radice deve essere catalog senza namespace")

(* Verifica UTF-8 canonico e caratteri ammessi da XML 1.0, prima
   di consegnare le stringhe a Xmlm per la serializzazione. *)
let validate_text context s =
  let bad () = fail "%s: stringa UTF-8 o carattere XML 1.0 non valido" context in
  let n = String.length s in
  let byte i = Char.code s.[i] in
  let rec loop i =
    if i < n then begin
      let first = byte i in
      let width, initial, minimum =
        if first < 0x80 then 1, first, 0
        else if first >= 0xC2 && first <= 0xDF then 2, first land 0x1F, 0x80
        else if first >= 0xE0 && first <= 0xEF then 3, first land 0x0F, 0x800
        else if first >= 0xF0 && first <= 0xF4 then 4, first land 0x07, 0x10000
        else bad ()
      in
      if n - i < width then bad ();
      let code = ref initial in
      for j = 1 to width - 1 do
        let b = byte (i + j) in
        if b land 0xC0 <> 0x80 then bad ();
        code := (!code lsl 6) lor (b land 0x3F)
      done;
      let c = !code in
      if c < minimum ||
         not (c = 0x09 || c = 0x0A || c = 0x0D ||
              (c >= 0x20 && c <= 0xD7FF) ||
              (c >= 0xE000 && c <= 0xFFFD) ||
              (c >= 0x10000 && c <= 0x10FFFF)) then bad ();
      loop (i + width)
    end
  in
  loop 0

let validate (catalog : catalog) =
  let podcasts = Hashtbl.create 16 in
  List.iter
    (fun (podcast : podcast) ->
      unique podcasts "catalog/podcast" podcast.id;
      let context = Printf.sprintf "catalog/podcast[%S]" podcast.id in
      validate_text (context ^ "/@id") podcast.id;
      validate_text (context ^ "/title") podcast.title;
      Option.iter (validate_text (context ^ "/description")) podcast.description;
      let episodes = Hashtbl.create 16 in
      List.iter
        (fun (episode : episode) ->
          unique episodes (context ^ "/episode") episode.id;
          let context = Printf.sprintf "%s/episode[%S]" context episode.id in
          validate_text (context ^ "/@id") episode.id;
          validate_text (context ^ "/title") episode.title;
          Option.iter (validate_text (context ^ "/link")) episode.link;
          if episode.duration < 0 then fail "%s: durata negativa" context)
        podcast.episodes)
    catalog

let format_duration seconds =
  Printf.sprintf "%02d:%02d:%02d"
    (seconds / 3600) ((seconds / 60) mod 60) (seconds mod 60)

let encode (catalog : catalog) =
  protect (fun () ->
    validate catalog;
    let buffer = Buffer.create 1024 in
    let output = Xmlm.make_output ~decl:true (`Buffer buffer) in
    let emit = Xmlm.output output in
    let start name attributes = emit (`El_start (("", name), attributes)) in
    let stop () = emit `El_end in
    let field name value =
      start name [];
      emit (`Data value);
      stop ()
    in
    emit (`Dtd None);
    start "catalog" [];
    List.iter
      (fun (podcast : podcast) ->
        start "podcast" [( ("", "id"), podcast.id )];
        field "title" podcast.title;
        Option.iter (field "description") podcast.description;
        List.iter
          (fun (episode : episode) ->
            start "episode" [( ("", "id"), episode.id )];
            field "title" episode.title;
            field "duration" (format_duration episode.duration);
            Option.iter (field "link") episode.link;
            stop ())
          podcast.episodes;
        stop ())
      catalog;
    stop ();
    Buffer.contents buffer)
