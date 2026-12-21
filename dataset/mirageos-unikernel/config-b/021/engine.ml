module Rooms = Map.Make (String)

type world = {
  rooms : World.room Rooms.t;
  start : string;
}

type session = {
  world : world;
  mutable location : string;
  mutable objects : string list Rooms.t;
  mutable inventory : string list;
}

type response = { lines : string list; quit : bool }

let valid_text label text =
  ignore (Unicode_text.key text);
  if String.trim text = "" || String.contains text '\n' || String.contains text '\r'
  then invalid_arg (label ^ ": testo vuoto o contenente newline")

let unique label values =
  let rec loop seen = function
    | [] -> ()
    | x :: xs ->
        let key = Unicode_text.key x in
        if List.mem key seen then invalid_arg (label ^ ": duplicato " ^ x);
        loop (key :: seen) xs
  in
  loop [] values

let configure (configuration : World.t) =
  let rooms = List.fold_left (fun map (room : World.room) ->
    valid_text "Identificativo stanza" room.id;
    if Rooms.mem room.id map then invalid_arg ("Stanza duplicata: " ^ room.id);
    ignore (Unicode_text.key room.description);
    List.iter (fun (direction, _) -> valid_text "Direzione" direction) room.exits;
    unique "Direzione" (List.map fst room.exits);
    List.iter (valid_text "Oggetto") room.objects;
    Rooms.add room.id room map
  ) Rooms.empty configuration.rooms in
  if not (Rooms.mem configuration.start rooms) then
    invalid_arg "La stanza iniziale non esiste";
  Rooms.iter (fun _ (room : World.room) ->
    List.iter (fun (_, target) ->
      if not (Rooms.mem target rooms) then invalid_arg ("Destinazione inesistente: " ^ target)
    ) room.exits
  ) rooms;
  unique "Oggetto" (List.concat_map (fun (r : World.room) -> r.objects) configuration.rooms);
  { rooms; start = configuration.start }

let create world = {
  world;
  location = world.start;
  objects = Rooms.map (fun (room : World.room) -> room.objects) world.rooms;
  inventory = [];
}

let list_or_empty values =
  match values with [] -> "nessuno" | _ -> String.concat ", " values

let look session =
  let room = Rooms.find session.location session.world.rooms in
  [room.description;
   "Uscite: " ^ list_or_empty (List.map fst room.exits);
   "Oggetti: " ^ list_or_empty (Rooms.find session.location session.objects)]

let reply lines = { lines; quit = false }

let split_command text =
  let text = String.trim text in
  let rec boundary i =
    if i = String.length text || text.[i] = ' ' || text.[i] = '\t' then i
    else boundary (i + 1)
  in
  let i = boundary 0 in
  String.sub text 0 i,
  String.trim (String.sub text i (String.length text - i))

let execute session text =
  match Unicode_text.uppercase text with
  | Error message -> reply [message]
  | Ok _ ->
      let verb, argument = split_command text in
      match Unicode_text.key verb, argument with
      | "GUARDA", "" -> reply (look session)
      | "INVENTARIO", "" ->
          reply ["Inventario: " ^ list_or_empty session.inventory]
      | "ESCI", "" -> { lines = ["Arrivederci!"]; quit = true }
      | "VAI", "" -> reply ["Uso: VAI direzione"]
      | "VAI", direction ->
          let room = Rooms.find session.location session.world.rooms in
          (match List.find_opt (fun (name, _) -> Unicode_text.equal name direction) room.exits with
           | None -> reply ["Direzione assente: " ^ direction]
           | Some (name, destination) ->
               session.location <- destination;
               reply (("Ti sposti verso " ^ name ^ ".") :: look session))
      | "PRENDI", "" -> reply ["Uso: PRENDI oggetto"]
      | "PRENDI", name ->
          let available = Rooms.find session.location session.objects in
          (match List.find_opt (Unicode_text.equal name) available with
           | None -> reply ["Oggetto non presente: " ^ name]
           | Some original ->
               session.objects <- Rooms.add session.location
                 (List.filter (fun item -> item <> original) available) session.objects;
               session.inventory <- session.inventory @ [original];
               reply ["Hai preso: " ^ original])
      | _ -> reply ["Comando sconosciuto. Comandi: GUARDA, VAI direzione, PRENDI oggetto, INVENTARIO, ESCI."]
