type flowering = { start_month : int; end_month : int }

type node =
  | Group of group
  | Species of species
and group = { name : string; children : node list }
and species = {
  scientific : string;
  common : string list;
  flowering : flowering option;
}

type path_element = Field of string | Index of int

type error = { path : path_element list; message : string }

exception Decode_error of error

let fail path message = raise (Decode_error { path; message })
let field path name = path @ [Field name]
let index path i = path @ [Index i]

let atom path = function
  | Sexplib.Sexp.Atom s -> s
  | Sexplib.Sexp.List _ -> fail path "Atteso un atomo"

let fields path expected values =
  let table = Hashtbl.create (List.length expected) in
  List.iteri (fun i value ->
    match value with
    | Sexplib.Sexp.List (Sexplib.Sexp.Atom key :: args) ->
        let p = field path key in
        if not (List.mem key expected) then fail p "Campo sconosciuto";
        if Hashtbl.mem table key then fail p "Campo ripetuto";
        Hashtbl.add table key args
    | _ -> fail (index path i) "Atteso un campo con nome"
  ) values;
  List.iter (fun key ->
    if not (Hashtbl.mem table key) then fail (field path key) "Campo mancante"
  ) expected;
  table

let one path = function
  | [value] -> value
  | _ -> fail path "Atteso esattamente un valore"

let month path sexp =
  let s = atom path sexp in
  match int_of_string_opt s with
  | Some n when n >= 1 && n <= 12 -> n
  | _ -> fail path "Il mese deve essere un intero da 1 a 12"

let rec decode path = function
  | Sexplib.Sexp.List (Sexplib.Sexp.Atom "group" :: values) ->
      let fs = fields path ["name"; "children"] values in
      let name_path = field path "name" in
      let name = atom name_path (one name_path (Hashtbl.find fs "name")) in
      let children_path = field path "children" in
      let children = List.mapi (fun i x -> decode (index children_path i) x) (Hashtbl.find fs "children") in
      Group { name; children }
  | Sexplib.Sexp.List (Sexplib.Sexp.Atom "species" :: values) ->
      let fs = fields path ["scientific"; "common"; "flowering"] values in
      let scientific_path = field path "scientific" in
      let scientific = atom scientific_path (one scientific_path (Hashtbl.find fs "scientific")) in
      let common_path = field path "common" in
      let common = List.mapi (fun i x -> atom (index common_path i) x) (Hashtbl.find fs "common") in
      let flowering_path = field path "flowering" in
      let flowering = match one flowering_path (Hashtbl.find fs "flowering") with
        | Sexplib.Sexp.Atom "none" -> None
        | Sexplib.Sexp.List [Sexplib.Sexp.Atom "months"; first; last] ->
            Some { start_month = month (index flowering_path 0) first;
                   end_month = month (index flowering_path 1) last }
        | _ -> fail flowering_path "Atteso none oppure (months INIZIO FINE)"
      in
      Species { scientific; common; flowering }
  | _ -> fail path "Atteso un nodo group o species"

let of_string input =
  try
    let sexp = Sexplib.Sexp.of_string input in
    try Ok (decode [] sexp) with Decode_error e -> Error e
  with exn -> Error { path = []; message = "S-expression non valida: " ^ Printexc.to_string exn }

let rec encode = function
  | Group { name; children } ->
      Sexplib.Sexp.List [Sexplib.Sexp.Atom "group";
        Sexplib.Sexp.List [Sexplib.Sexp.Atom "name"; Sexplib.Sexp.Atom name];
        Sexplib.Sexp.List (Sexplib.Sexp.Atom "children" :: List.map encode children)]
  | Species { scientific; common; flowering } ->
      let flowering = match flowering with
        | None -> Sexplib.Sexp.Atom "none"
        | Some { start_month; end_month } ->
            if start_month < 1 || start_month > 12 || end_month < 1 || end_month > 12 then
              invalid_arg "Botanical_sexp.to_string: mesi fuori dall'intervallo 1..12";
            Sexplib.Sexp.List [Sexplib.Sexp.Atom "months";
              Sexplib.Sexp.Atom (string_of_int start_month);
              Sexplib.Sexp.Atom (string_of_int end_month)]
      in
      Sexplib.Sexp.List [Sexplib.Sexp.Atom "species";
        Sexplib.Sexp.List [Sexplib.Sexp.Atom "scientific"; Sexplib.Sexp.Atom scientific];
        Sexplib.Sexp.List (Sexplib.Sexp.Atom "common" :: List.map (fun s -> Sexplib.Sexp.Atom s) common);
        Sexplib.Sexp.List [Sexplib.Sexp.Atom "flowering"; flowering]]

let to_string node = Sexplib.Sexp.to_string_hum (encode node)
