type room = {
  id : string;
  description : string;
  exits : (string * string) list;
  objects : string list;
}

type t = {
  start : string;
  rooms : room list;
}

(* Modificare questa porta prima di configurare/compilare l'unikernel. *)
let port = 2323
let max_command_bytes = 4096

let configuration = {
  start = "atrio";
  rooms = [
    {
      id = "atrio";
      description = "Sei nell'atrio. Una lampada illumina la porta.";
      exits = ["NORD", "biblioteca"];
      objects = ["Chiave di ottone"];
    };
    {
      id = "biblioteca";
      description = "Sei nella biblioteca, tra scaffali polverosi.";
      exits = ["SUD", "atrio"; "EST", "giardino"];
      objects = ["Libro blu"];
    };
    {
      id = "giardino";
      description = "Sei nel giardino. Senti il profumo dei fiori.";
      exits = ["OVEST", "biblioteca"];
      objects = [];
    };
  ];
}
