type axis = Horizontal | Vertical

type panel = {
  id : string;
  title : string;
  open_ : bool;
  tabs : string list;
}

type layout =
  | Panel of panel
  | Split of axis * (int * layout) list

type path_element = Child of int | Field of string

type decode_error = {
  path : path_element list;
  message : string;
}

open Sexplib

let atom s = Sexp.Atom s
let field name values = Sexp.List (atom name :: values)

let rec encode_node = function
  | Panel p ->
      Sexp.List
        [ atom "panel";
          field "id" [atom p.id];
          field "title" [atom p.title];
          field "open" [atom (string_of_bool p.open_)];
          field "tabs" (List.map atom p.tabs) ]
  | Split (axis, children) ->
      if List.length children < 2 then
        invalid_arg "Layout_sexp.encode: a split needs at least two children";
      let encode_child (weight, node) =
        if weight <= 0 then
          invalid_arg "Layout_sexp.encode: weights must be positive";
        Sexp.List [atom (string_of_int weight); encode_node node]
      in
      Sexp.List
        [ atom "split";
          field "axis" [atom (match axis with Horizontal -> "horizontal" | Vertical -> "vertical")];
          field "children" (List.map encode_child children) ]

let encode layout =
  Sexp.to_string_hum
    (Sexp.List [atom "layout"; field "version" [atom "2"]; encode_node layout])

exception Decode_error of decode_error

let fail path message = raise (Decode_error { path; message })
let at path name = path @ [Field name]

let collect_fields path allowed fields =
  let table = Hashtbl.create (List.length allowed) in
  List.iter
    (function
      | Sexp.List (Sexp.Atom name :: values) ->
          let field_path = at path name in
          if not (List.mem name allowed) then fail field_path "unknown field";
          if Hashtbl.mem table name then fail field_path "duplicate field";
          Hashtbl.add table name values
      | _ -> fail path "expected a named field")
    fields;
  table

let required path table name =
  match Hashtbl.find_opt table name with
  | Some values -> values
  | None -> fail (at path name) "missing field"

let single_atom path = function
  | [Sexp.Atom value] -> value
  | _ -> fail path "expected exactly one atom"

let parse_bool path = function
  | "true" -> true
  | "false" -> false
  | _ -> fail path "expected true or false"

let rec decode_node version path = function
  | Sexp.List (Sexp.Atom "panel" :: fields) ->
      let table = collect_fields path ["id"; "title"; "open"; "tabs"] fields in
      let get_atom name = single_atom (at path name) (required path table name) in
      let id = get_atom "id" in
      let title = get_atom "title" in
      let open_ =
        match Hashtbl.find_opt table "open" with
        | None when version = 1 -> true
        | None -> fail (at path "open") "missing field"
        | Some values -> parse_bool (at path "open") (single_atom (at path "open") values)
      in
      let tabs =
        List.map
          (function
            | Sexp.Atom tab -> tab
            | _ -> fail (at path "tabs") "expected tab atoms")
          (required path table "tabs")
      in
      Panel { id; title; open_; tabs }
  | Sexp.List (Sexp.Atom "split" :: fields) ->
      let table = collect_fields path ["axis"; "children"] fields in
      let axis =
        match single_atom (at path "axis") (required path table "axis") with
        | "horizontal" -> Horizontal
        | "vertical" -> Vertical
        | _ -> fail (at path "axis") "expected horizontal or vertical"
      in
      let children = required path table "children" in
      if List.length children < 2 then
        fail (at path "children") "a split needs at least two children";
      let children =
        List.mapi
          (fun index child ->
            let child_path = path @ [Child index] in
            match child with
            | Sexp.List [weight; node] ->
                let weight_path = at child_path "weight" in
                let weight =
                  match weight with
                  | Sexp.Atom text ->
                      (match int_of_string_opt text with
                       | Some n when n > 0 -> n
                       | _ -> fail weight_path "expected a positive integer weight")
                  | _ -> fail weight_path "expected a positive integer weight"
                in
                (weight, decode_node version child_path node)
            | _ -> fail child_path "expected a pair (weight node)")
          children
      in
      Split (axis, children)
  | Sexp.List (Sexp.Atom tag :: _) -> fail path ("unknown node: " ^ tag)
  | _ -> fail path "expected a panel or split node"

let decode input =
  try
    let sexps =
      try Sexp.of_string_many input
      with exn -> fail [] ("invalid S-expression: " ^ Printexc.to_string exn)
    in
    let document =
      match sexps with
      | [document] -> document
      | _ -> fail [] "expected exactly one S-expression"
    in
    let version, node =
      match document with
      | Sexp.List [Sexp.Atom "layout"; version_field; node] ->
          let version =
            match version_field with
            | Sexp.List [Sexp.Atom "version"; Sexp.Atom "1"] -> 1
            | Sexp.List [Sexp.Atom "version"; Sexp.Atom "2"] -> 2
            | _ -> fail [Field "version"] "expected version 1 or 2"
          in
          (version, node)
      | _ -> fail [] "expected (layout (version 1|2) NODE)"
    in
    Ok (decode_node version [] node)
  with Decode_error error -> Error error
