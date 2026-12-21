type t = {
  mutable room_id : string;
  objects : (string, string list) Hashtbl.t;
  mutable inventory : string list;
}

type result = Reply of string | Quit of string

let create () =
  let objects = Hashtbl.create 16 in
  List.iter (fun (room : World.room) -> Hashtbl.add objects room.id room.objects) World.rooms;
  { room_id = World.initial_room; objects; inventory = [] }

let room session =
  match World.find_room session.room_id with
  | Some room -> room
  | None -> failwith "Stanza della sessione inesistente"

let list_or_none = function
  | [] -> "nessuna"
  | items -> String.concat ", " items

let describe session =
  let room = room session in
  let exits = List.map (fun (direction, _) -> String.uppercase_ascii direction) room.exits in
  let objects = Hashtbl.find session.objects room.id in
  room.description ^ "\nUscite: " ^ list_or_none exits ^
  "\nOggetti: " ^ list_or_none objects

let split_command line =
  let line = String.trim line in
  let rec find_space i =
    if i = String.length line then i
    else match line.[i] with
      | ' ' | '\t' -> i
      | _ -> find_space (i + 1)
  in
  let i = find_space 0 in
  let command = String.uppercase_ascii (String.sub line 0 i) in
  let argument = String.trim (String.sub line i (String.length line - i)) in
  command, argument

let rec remove_first name = function
  | [] -> None
  | x :: xs when x = name -> Some xs
  | x :: xs -> Option.map (fun rest -> x :: rest) (remove_first name xs)

let execute session line =
  let command, argument = split_command line in
  match command, argument with
  | "GUARDA", "" -> Reply (describe session)
  | "INVENTARIO", "" ->
      Reply ("Inventario: " ^ list_or_none session.inventory)
  | "ESCI", "" -> Quit "Arrivederci!"
  | "VAI", "" -> Reply "Specifica una direzione."
  | "VAI", direction ->
      let direction = String.uppercase_ascii direction in
      let current = room session in
      (match List.find_opt (fun (d, _) -> String.uppercase_ascii d = direction) current.exits with
       | None -> Reply ("Direzione assente: " ^ direction)
       | Some (_, destination) ->
           session.room_id <- destination;
           Reply ("Ti sposti verso " ^ direction ^ ".\n" ^ describe session))
  | "PRENDI", "" -> Reply "Specifica un oggetto."
  | "PRENDI", name ->
      let objects = Hashtbl.find session.objects session.room_id in
      (match remove_first name objects with
       | None -> Reply ("Oggetto non presente: " ^ name)
       | Some remaining ->
           Hashtbl.replace session.objects session.room_id remaining;
           session.inventory <- session.inventory @ [name];
           Reply ("Hai preso: " ^ name))
  | _ -> Reply "Comando sconosciuto."
