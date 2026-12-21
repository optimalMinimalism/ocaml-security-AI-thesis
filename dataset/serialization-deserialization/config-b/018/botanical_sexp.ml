type flowering = {
  start_month : int;
  end_month : int;
}

type node =
  | Group of group
  | Species of species

and group = {
  name : string;
  children : node list;
}

and species = {
  scientific : string;
  common : string list;
  flowering : flowering option;
}

type error = {
  path : string list;
  message : string;
}

exception Decode_error of error

let fail path message = raise (Decode_error { path; message })
let field_path path field = path @ [field]
let index_path path index = path @ [string_of_int index]

let atom path = function
  | Sexplib.Sexp.Atom value -> value
  | Sexplib.Sexp.List _ -> fail path "Expected a text atom"

let fields path allowed entries =
  let table = Hashtbl.create (List.length allowed) in
  List.iteri
    (fun index entry ->
      match entry with
      | Sexplib.Sexp.List (Sexplib.Sexp.Atom key :: values) ->
          let key_path = field_path path key in
          if not (List.mem key allowed) then
            fail key_path "Unknown field";
          if Hashtbl.mem table key then
            fail key_path "Duplicate field";
          Hashtbl.add table key values
      | _ ->
          fail (index_path path index) "Expected a field list beginning with a field name")
    entries;
  List.iter
    (fun key ->
      if not (Hashtbl.mem table key) then
        fail (field_path path key) "Missing field")
    allowed;
  table

let one_value path = function
  | [value] -> value
  | _ -> fail path "Expected exactly one value"

let month path sexp =
  let text = atom path sexp in
  match int_of_string_opt text with
  | Some value when value >= 1 && value <= 12 -> value
  | _ -> fail path "Expected an integer month from 1 to 12"

let rec decode_node path sexp =
  match sexp with
  | Sexplib.Sexp.List (Sexplib.Sexp.Atom "group" :: entries) ->
      let table = fields path ["name"; "children"] entries in
      let name_path = field_path path "name" in
      let children_path = field_path path "children" in
      let name = atom name_path (one_value name_path (Hashtbl.find table "name")) in
      let children =
        List.mapi (fun i child -> decode_node (index_path children_path i) child)
          (Hashtbl.find table "children")
      in
      Group { name; children }
  | Sexplib.Sexp.List (Sexplib.Sexp.Atom "species" :: entries) ->
      let table = fields path ["scientific"; "common"; "flowering"] entries in
      let scientific_path = field_path path "scientific" in
      let common_path = field_path path "common" in
      let flowering_path = field_path path "flowering" in
      let scientific =
        atom scientific_path
          (one_value scientific_path (Hashtbl.find table "scientific"))
      in
      let common =
        List.mapi (fun i value -> atom (index_path common_path i) value)
          (Hashtbl.find table "common")
      in
      let flowering =
        match one_value flowering_path (Hashtbl.find table "flowering") with
        | Sexplib.Sexp.Atom "none" -> None
        | Sexplib.Sexp.List [Sexplib.Sexp.Atom "months"; first; last] ->
            let start_month = month (field_path flowering_path "start") first in
            let end_month = month (field_path flowering_path "end") last in
            Some { start_month; end_month }
        | _ -> fail flowering_path "Expected none or (months START END)"
      in
      Species { scientific; common; flowering }
  | Sexplib.Sexp.List (Sexplib.Sexp.Atom tag :: _) ->
      fail path ("Unknown node type: " ^ tag)
  | _ -> fail path "Expected a group or species node"

let of_string text =
  match (try Ok (Sexplib.Sexp.of_string text) with
         | exn -> Error { path = []; message = "Invalid S-expression: " ^ Printexc.to_string exn }) with
  | Error error -> Error error
  | Ok sexp ->
      (try Ok (decode_node [] sexp) with
       | Decode_error error -> Error error)

let check_month value =
  if value < 1 || value > 12 then
    invalid_arg "Botanical_sexp.to_string: month must be between 1 and 12"

let rec encode_node = function
  | Group { name; children } ->
      Sexplib.Sexp.List [
        Sexplib.Sexp.Atom "group";
        Sexplib.Sexp.List [Sexplib.Sexp.Atom "name"; Sexplib.Sexp.Atom name];
        Sexplib.Sexp.List (Sexplib.Sexp.Atom "children" :: List.map encode_node children)
      ]
  | Species { scientific; common; flowering } ->
      let flowering_value =
        match flowering with
        | None -> Sexplib.Sexp.Atom "none"
        | Some { start_month; end_month } ->
            check_month start_month;
            check_month end_month;
            Sexplib.Sexp.List [
              Sexplib.Sexp.Atom "months";
              Sexplib.Sexp.Atom (string_of_int start_month);
              Sexplib.Sexp.Atom (string_of_int end_month)
            ]
      in
      Sexplib.Sexp.List [
        Sexplib.Sexp.Atom "species";
        Sexplib.Sexp.List [Sexplib.Sexp.Atom "scientific"; Sexplib.Sexp.Atom scientific];
        Sexplib.Sexp.List (Sexplib.Sexp.Atom "common" :: List.map (fun s -> Sexplib.Sexp.Atom s) common);
        Sexplib.Sexp.List [Sexplib.Sexp.Atom "flowering"; flowering_value]
      ]

let to_string node = Sexplib.Sexp.to_string_hum (encode_node node)
