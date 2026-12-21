type axis = Horizontal | Vertical

type layout =
  | Panel of {
      id : string;
      title : string;
      open_ : bool;
      tabs : string list;
    }
  | Split of {
      axis : axis;
      children : (int * layout) list;
    }

type path_element = Child of int | Field of string

type decode_error = {
  path : path_element list;
  message : string;
}

exception Invalid of decode_error

let fail path message = raise (Invalid { path; message })
let field path name = path @ [Field name]
let atom s = Sexplib.Sexp.Atom s
let list xs = Sexplib.Sexp.List xs

let rec sexp_of_node = function
  | Panel { id; title; open_; tabs } ->
      list [atom "panel"; list [atom "id"; atom id];
            list [atom "title"; atom title];
            list [atom "open"; atom (string_of_bool open_)];
            list (atom "tabs" :: List.map atom tabs)]
  | Split { axis; children } ->
      if List.length children < 2 then
        invalid_arg "Layout_sexp.encode: a split needs at least two children";
      let child (weight, node) =
        if weight <= 0 then
          invalid_arg "Layout_sexp.encode: weights must be positive";
        list [atom (string_of_int weight); sexp_of_node node]
      in
      let axis = match axis with Horizontal -> "horizontal" | Vertical -> "vertical" in
      list [atom "split"; list [atom "axis"; atom axis];
            list (atom "children" :: List.map child children)]

let encode layout =
  Sexplib.Sexp.to_string_hum
    (list [atom "layout"; list [atom "version"; atom "2"]; sexp_of_node layout])

let fields path allowed entries =
  let table = Hashtbl.create (List.length allowed) in
  List.iter (function
    | Sexplib.Sexp.List (Sexplib.Sexp.Atom name :: values) ->
        let p = field path name in
        if not (List.mem name allowed) then fail p "unknown field";
        if Hashtbl.mem table name then fail p "duplicate field";
        Hashtbl.add table name values
    | _ -> fail path "expected a named field") entries;
  table

let required path table name =
  match Hashtbl.find_opt table name with
  | Some values -> values
  | None -> fail (field path name) "missing field"

let one_atom path = function
  | [Sexplib.Sexp.Atom value] -> value
  | _ -> fail path "expected exactly one atom"

let rec node version path = function
  | Sexplib.Sexp.List (Sexplib.Sexp.Atom "panel" :: entries) ->
      let t = fields path ["id"; "title"; "open"; "tabs"] entries in
      let get name = one_atom (field path name) (required path t name) in
      let id = get "id" in
      let title = get "title" in
      let open_ =
        match Hashtbl.find_opt t "open" with
        | None when version = 1 -> true
        | None -> fail (field path "open") "missing field"
        | Some values ->
            match one_atom (field path "open") values with
            | "true" -> true
            | "false" -> false
            | _ -> fail (field path "open") "expected true or false"
      in
      let tabs = List.map (function
        | Sexplib.Sexp.Atom s -> s
        | _ -> fail (field path "tabs") "expected tab atoms")
        (required path t "tabs") in
      Panel { id; title; open_; tabs }
  | Sexplib.Sexp.List (Sexplib.Sexp.Atom "split" :: entries) ->
      let t = fields path ["axis"; "children"] entries in
      let axis =
        match one_atom (field path "axis") (required path t "axis") with
        | "horizontal" -> Horizontal
        | "vertical" -> Vertical
        | _ -> fail (field path "axis") "expected horizontal or vertical"
      in
      let entries = required path t "children" in
      if List.length entries < 2 then
        fail (field path "children") "expected at least two children";
      let children = List.mapi (fun index entry ->
        let child_path = path @ [Child index] in
        match entry with
        | Sexplib.Sexp.List [Sexplib.Sexp.Atom raw; subtree] ->
            let weight =
              match int_of_string_opt raw with
              | Some n when n > 0 -> n
              | _ -> fail (field child_path "weight") "expected a positive integer"
            in
            (weight, node version child_path subtree)
        | _ -> fail child_path "expected a pair (weight node)") entries in
      Split { axis; children }
  | _ -> fail path "expected a panel or split node"

let decode input =
  try
    let document =
      try Sexplib.Sexp.of_string input with
      | exn -> fail [] ("invalid S-expression: " ^ Printexc.to_string exn)
    in
    match document with
    | Sexplib.Sexp.List [Sexplib.Sexp.Atom "layout"; version_field; root] ->
        let version =
          match version_field with
          | Sexplib.Sexp.List [Sexplib.Sexp.Atom "version"; Sexplib.Sexp.Atom "1"] -> 1
          | Sexplib.Sexp.List [Sexplib.Sexp.Atom "version"; Sexplib.Sexp.Atom "2"] -> 2
          | _ -> fail [Field "version"] "expected version 1 or 2"
        in
        Ok (node version [] root)
    | _ -> fail [] "expected (layout (version 1|2) NODE)"
  with Invalid error -> Error error
