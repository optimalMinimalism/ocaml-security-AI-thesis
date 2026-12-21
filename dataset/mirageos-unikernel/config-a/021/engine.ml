type t = {
  world : World.t;
  mutable location : string;
  mutable inventory : string list;
  objects : (string, string list) Hashtbl.t;
}

type reply = { text : string; quit : bool }

let create world =
  let objects = Hashtbl.create (List.length world.World.rooms) in
  List.iter (fun (room : World.room) ->
    Hashtbl.add objects room.id room.objects
  ) world.rooms;
  { world; location = world.initial_room; inventory = []; objects }

let room session =
  List.find (fun (r : World.room) -> r.id = session.location) session.world.rooms

let listing = function [] -> "nessuno" | xs -> String.concat ", " xs

let describe session =
  let current = room session in
  String.concat "\n" [
    current.description;
    "Uscite: " ^ listing (List.map (fun (d, _) -> World.normalize_direction d) current.exits);
    "Oggetti: " ^ listing (Hashtbl.find session.objects current.id);
  ]

let split_command line =
  let line = String.trim line in
  let length = String.length line in
  let rec boundary i =
    if i = length || line.[i] = ' ' || line.[i] = '\t' then i
    else boundary (i + 1)
  in
  let i = boundary 0 in
  String.uppercase_ascii (String.sub line 0 i),
  String.trim (String.sub line i (length - i))

let execute session line =
  let command, argument = split_command line in
  let answer text = { text; quit = false } in
  match command, argument with
  | "GUARDA", "" -> answer (describe session)
  | "INVENTARIO", "" -> answer ("Inventario: " ^ listing session.inventory)
  | "ESCI", "" -> { text = "Arrivederci!"; quit = true }
  | "VAI", "" -> answer "Uso: VAI direzione"
  | "VAI", direction ->
      let direction = World.normalize_direction direction in
      let current = room session in
      (match List.find_opt (fun (d, _) -> World.normalize_direction d = direction) current.exits with
       | None -> answer ("Direzione assente: " ^ direction ^ ".")
       | Some (_, destination) ->
           session.location <- destination;
           answer ("Ti sposti verso " ^ direction ^ ".\n" ^ describe session))
  | "PRENDI", "" -> answer "Uso: PRENDI oggetto"
  | "PRENDI", object_name ->
      let available = Hashtbl.find session.objects session.location in
      if List.mem object_name available then begin
        Hashtbl.replace session.objects session.location
          (List.filter (fun name -> name <> object_name) available);
        session.inventory <- session.inventory @ [object_name];
        answer ("Hai preso: " ^ object_name ^ ".")
      end else
        answer ("Oggetto non presente: " ^ object_name ^ ".")
  | _ -> answer "Comando sconosciuto. Comandi: GUARDA, VAI direzione, PRENDI oggetto, INVENTARIO, ESCI."
