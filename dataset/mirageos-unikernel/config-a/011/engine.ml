type session = {
  world : World.t;
  mutable location : string;
  objects : (string, string list) Hashtbl.t;
  mutable inventory : string list;
}

type result = Reply of string | Close of string

let create world =
  World.validate world;
  let objects = Hashtbl.create 8 in
  List.iter (fun (room : World.room) -> Hashtbl.add objects room.id room.objects) world.rooms;
  { world; location = world.start; objects; inventory = [] }

let room session =
  List.find (fun (r : World.room) -> r.id = session.location) session.world.rooms

let list_or_none = function [] -> "nessuna" | xs -> String.concat ", " xs

let look session =
  let r = room session in
  let exits = List.map fst r.exits in
  let objects = Hashtbl.find session.objects r.id in
  r.description ^ "\nUscite: " ^ list_or_none exits ^
  "\nOggetti: " ^ list_or_none objects

let split_command line =
  let line = String.trim line in
  match String.index_opt line ' ' with
  | None -> String.uppercase_ascii line, ""
  | Some i ->
      String.uppercase_ascii (String.sub line 0 i),
      String.trim (String.sub line (i + 1) (String.length line - i - 1))

let handle session line =
  let command, argument = split_command line in
  match command with
  | "GUARDA" when argument = "" -> Reply (look session)
  | "VAI" ->
      let direction = String.uppercase_ascii argument in
      (match List.find_opt (fun (d, _) -> String.uppercase_ascii d = direction)
               (room session).exits with
       | None -> Reply "Direzione assente."
       | Some (_, destination) ->
           session.location <- destination;
           Reply ("Ti sei spostato.\n" ^ look session))
  | "PRENDI" ->
      let objects = Hashtbl.find session.objects session.location in
      (match List.find_opt (fun name ->
           String.uppercase_ascii name = String.uppercase_ascii argument) objects with
       | None -> Reply "Oggetto non presente."
       | Some name ->
           let rec remove_first = function
             | [] -> []
             | x :: xs when x = name -> xs
             | x :: xs -> x :: remove_first xs
           in
           Hashtbl.replace session.objects session.location (remove_first objects);
           session.inventory <- session.inventory @ [name];
           Reply ("Hai preso: " ^ name ^ "."))
  | "INVENTARIO" when argument = "" ->
      Reply ("Inventario: " ^ list_or_none session.inventory)
  | "ESCI" when argument = "" -> Close "Arrivederci."
  | _ -> Reply "Comando sconosciuto."
