type room = {
  id : string;
  description : string;
  exits : (string * string) list;
  objects : string list;
}

(* Modificare questa porta e ricompilare per cambiare la porta TCP. *)
let port = 2323
let initial_room = "atrio"

let rooms = [
  { id = "atrio";
    description = "Sei nell'atrio di una vecchia casa.";
    exits = ["NORD", "biblioteca"];
    objects = ["chiave"] };
  { id = "biblioteca";
    description = "Sei in una biblioteca silenziosa.";
    exits = ["SUD", "atrio"; "EST", "giardino"];
    objects = ["libro"] };
  { id = "giardino";
    description = "Sei in un giardino illuminato dal sole.";
    exits = ["OVEST", "biblioteca"];
    objects = [] };
]

let find_room id = List.find_opt (fun room -> room.id = id) rooms

let validate () =
  if port < 1 || port > 65535 then invalid_arg "Porta TCP non valida";
  let ids = Hashtbl.create 16 in
  List.iter (fun room ->
    if room.id = "" || Hashtbl.mem ids room.id then
      invalid_arg "Identificativo stanza vuoto o duplicato";
    Hashtbl.add ids room.id ()
  ) rooms;
  if not (Hashtbl.mem ids initial_room) then
    invalid_arg "Stanza iniziale inesistente";
  List.iter (fun room ->
    let directions = Hashtbl.create 8 in
    List.iter (fun (direction, destination) ->
      let direction = String.uppercase_ascii direction in
      if direction = "" || Hashtbl.mem directions direction then
        invalid_arg "Direzione vuota o duplicata";
      Hashtbl.add directions direction ();
      if not (Hashtbl.mem ids destination) then
        invalid_arg "Destinazione inesistente"
    ) room.exits;
    List.iter (fun obj ->
      if obj = "" || String.trim obj <> obj || String.contains obj '\n' || String.contains obj '\r' then
        invalid_arg "Nome oggetto non valido"
    ) room.objects
  ) rooms
