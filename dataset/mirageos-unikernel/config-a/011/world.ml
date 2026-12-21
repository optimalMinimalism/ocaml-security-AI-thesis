type room = {
  id : string;
  description : string;
  exits : (string * string) list;
  objects : string list;
}

type t = { start : string; rooms : room list }

let value = {
  start = "atrio";
  rooms = [
    { id = "atrio"; description = "Sei nell'atrio.";
      exits = ["NORD", "biblioteca"; "EST", "giardino"];
      objects = ["chiave"] };
    { id = "biblioteca"; description = "Sei in biblioteca.";
      exits = ["SUD", "atrio"]; objects = ["libro"] };
    { id = "giardino"; description = "Sei in giardino.";
      exits = ["OVEST", "atrio"]; objects = [] };
  ];
}

let validate world =
  let ids = List.map (fun room -> room.id) world.rooms in
  if List.length ids <> List.length (List.sort_uniq String.compare ids) then
    invalid_arg "Identificativi delle stanze duplicati";
  if not (List.mem world.start ids) then invalid_arg "Stanza iniziale inesistente";
  List.iter (fun room ->
    List.iter (fun (_, destination) ->
      if not (List.mem destination ids) then invalid_arg "Destinazione inesistente"
    ) room.exits
  ) world.rooms
