type room = {
  id : string;
  description : string;
  exits : (string * string) list;
  objects : string list;
}

type t = {
  rooms : room list;
  initial_room : string;
}

let normalize_direction = String.uppercase_ascii

let validate world =
  let unique what xs =
    let seen = Hashtbl.create 16 in
    List.iter (fun x ->
      if Hashtbl.mem seen x then
        invalid_arg ("Configurazione: " ^ what ^ " duplicato: " ^ x);
      Hashtbl.add seen x ()) xs
  in
  let valid_name what name =
    if name = "" || String.trim name <> name ||
       String.contains name '\n' || String.contains name '\r' then
      invalid_arg ("Configurazione: " ^ what ^ " non valido")
  in
  unique "identificativo stanza" (List.map (fun r -> r.id) world.rooms);
  let exists id = List.exists (fun r -> r.id = id) world.rooms in
  if not (exists world.initial_room) then
    invalid_arg "Configurazione: stanza iniziale inesistente";
  List.iter (fun r ->
    valid_name "identificativo stanza" r.id;
    unique "direzione" (List.map (fun (d, _) -> normalize_direction d) r.exits);
    List.iter (fun (direction, destination) ->
      valid_name "direzione" direction;
      if not (exists destination) then
        invalid_arg ("Configurazione: destinazione inesistente: " ^ destination)
    ) r.exits;
    List.iter (valid_name "nome oggetto") r.objects
  ) world.rooms;
  unique "oggetto" (List.concat_map (fun r -> r.objects) world.rooms)

let configured = {
  initial_room = "atrio";
  rooms = [
    {
      id = "atrio";
      description = "Sei nell'atrio di una piccola casa.";
      exits = ["NORD", "biblioteca"; "EST", "giardino"];
      objects = ["chiave di ottone"];
    };
    {
      id = "biblioteca";
      description = "Scaffali di libri circondano una scrivania.";
      exits = ["SUD", "atrio"];
      objects = ["taccuino blu"];
    };
    {
      id = "giardino";
      description = "Un sentiero attraversa il giardino silenzioso.";
      exits = ["OVEST", "atrio"];
      objects = [];
    };
  ];
}
