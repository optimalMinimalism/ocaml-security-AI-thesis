type axis = Horizontal | Vertical

type layout =
  | Panel of {
      id : string;
      title : string;
      is_open : bool;
      tabs : string list;
    }
  | Split of {
      axis : axis;
      children : (int * layout) list;
    }

type path_step =
  | Child of int
  | Field of string

type decode_error = {
  path : path_step list;
  description : string;
}

module S = Sexplib.Sexp

let ( let* ) result f =
  match result with
  | Ok value -> f value
  | Error error -> Error error

let fail path description = Error { path; description }
let field_path path name = path @ [Field name]
let child_path path index = path @ [Child index]

let string_of_path path =
  List.fold_left
    (fun text -> function
      | Child index -> text ^ ".children[" ^ string_of_int index ^ "]"
      | Field name -> text ^ "." ^ name)
    "$" path

let string_of_decode_error error =
  string_of_path error.path ^ ": " ^ error.description

(* A field's tail is retained because tabs and children have variable arity. *)
let collect_fields path allowed expressions =
  let rec loop seen = function
    | [] -> Ok seen
    | S.List (S.Atom name :: values) :: rest ->
        let at = field_path path name in
        if not (List.mem name allowed) then
          fail at ("Unknown field: " ^ name)
        else if List.mem_assoc name seen then
          fail at ("Repeated field: " ^ name)
        else
          loop ((name, values) :: seen) rest
    | _ :: _ ->
        fail path "Expected a named field of the form (name value ...)"
  in
  loop [] expressions

let required path name fields =
  match List.assoc_opt name fields with
  | Some values -> Ok values
  | None -> fail (field_path path name) "Missing required field"

let single_atom path = function
  | [S.Atom value] -> Ok value
  | _ -> fail path "Expected exactly one atom"

let required_atom path name fields =
  let* values = required path name fields in
  single_atom (field_path path name) values

let boolean path = function
  | "true" -> Ok true
  | "false" -> Ok false
  | _ -> fail path "Expected true or false"

let positive_weight path = function
  | S.List _ -> fail path "Expected a positive decimal integer atom"
  | S.Atom text ->
      let decimal =
        String.length text > 0
        && String.for_all (fun c -> c >= '0' && c <= '9') text
      in
      if not decimal then
        fail path "Expected a positive decimal integer"
      else
        match int_of_string_opt text with
        | Some weight when weight > 0 -> Ok weight
        | _ -> fail path "Weight must be positive and fit in an OCaml int"

let decode_tabs path expressions =
  let rec loop index acc = function
    | [] -> Ok (List.rev acc)
    | S.Atom tab :: rest -> loop (index + 1) (tab :: acc) rest
    | _ :: _ ->
        fail path (Printf.sprintf "Tab at index %d must be an atom" index)
  in
  loop 0 [] expressions

let rec decode_node version path = function
  | S.List (S.Atom "panel" :: expressions) ->
      let* fields =
        collect_fields path ["id"; "title"; "open"; "tabs"] expressions
      in
      let* id = required_atom path "id" fields in
      let* title = required_atom path "title" fields in
      let* is_open =
        match List.assoc_opt "open" fields with
        | None when version = 1 -> Ok true
        | None -> fail (field_path path "open") "Missing required field"
        | Some values ->
            let at = field_path path "open" in
            let* value = single_atom at values in
            boolean at value
      in
      let* tab_values = required path "tabs" fields in
      let* tabs = decode_tabs (field_path path "tabs") tab_values in
      Ok (Panel { id; title; is_open; tabs })
  | S.List (S.Atom "split" :: expressions) ->
      let* fields = collect_fields path ["axis"; "children"] expressions in
      let* axis_text = required_atom path "axis" fields in
      let* axis =
        match axis_text with
        | "horizontal" -> Ok Horizontal
        | "vertical" -> Ok Vertical
        | _ ->
            fail (field_path path "axis") "Expected horizontal or vertical"
      in
      let* entries = required path "children" fields in
      (match entries with
       | [] | [_] ->
           fail (field_path path "children")
             "A split must contain at least two children"
       | _ ->
           let rec loop index acc = function
             | [] -> Ok (Split { axis; children = List.rev acc })
             | entry :: rest ->
                 let at = child_path path index in
                 (match entry with
                  | S.List [weight_sexp; node_sexp] ->
                      let* weight =
                        positive_weight (field_path at "weight") weight_sexp
                      in
                      let* node = decode_node version at node_sexp in
                      loop (index + 1) ((weight, node) :: acc) rest
                  | _ -> fail at "Expected a child of the form (WEIGHT NODE)")
           in
           loop 0 [] entries)
  | S.List (S.Atom tag :: _) ->
      fail path ("Unknown node kind: " ^ tag)
  | _ -> fail path "Expected a panel or split list"

let decode_document = function
  | S.List (S.Atom "layout" :: entries) ->
      let rec collect version node = function
        | [] -> Ok (version, node)
        | S.List (S.Atom "version" :: values) :: rest ->
            (match version with
             | Some _ -> fail [Field "version"] "Repeated field: version"
             | None -> collect (Some values) node rest)
        | (S.List (S.Atom ("panel" | "split") :: _) as value) :: rest ->
            (match node with
             | Some _ -> fail [] "Repeated layout node"
             | None -> collect version (Some value) rest)
        | S.List (S.Atom name :: _) :: _ ->
            fail [Field name] ("Unknown document field or node kind: " ^ name)
        | _ :: _ -> fail [] "Expected a version field and a layout node"
      in
      let* version_values, node = collect None None entries in
      let* version =
        match version_values with
        | None -> fail [Field "version"] "Missing required field"
        | Some values ->
            let* text = single_atom [Field "version"] values in
            (match text with
             | "1" -> Ok 1
             | "2" -> Ok 2
             | _ -> fail [Field "version"] "Unsupported version; expected 1 or 2")
      in
      (match node with
       | None -> fail [] "Missing layout node"
       | Some value -> decode_node version [] value)
  | _ -> fail [] "Expected (layout (version VERSION) NODE)"

let decode text =
  let parsed =
    try Ok (S.scan_sexps (Lexing.from_string text)) with
    | S.Parse_error _ as exn ->
        fail [] ("Invalid S-expression: " ^ Printexc.to_string exn)
    | Failure message -> fail [] ("Invalid S-expression: " ^ message)
  in
  let* expressions = parsed in
  match expressions with
  | [expression] -> decode_document expression
  | [] -> fail [] "Expected one S-expression; input is empty"
  | _ -> fail [] "Expected exactly one S-expression; found additional expressions"

let encode layout =
  let atom text = S.Atom text in
  let field name values = S.List (atom name :: values) in
  let invalid path description =
    invalid_arg
      ("Layout_sexp.encode: " ^ string_of_decode_error { path; description })
  in
  let rec node path = function
    | Panel { id; title; is_open; tabs } ->
        S.List [
          atom "panel";
          field "id" [atom id];
          field "title" [atom title];
          field "open" [atom (string_of_bool is_open)];
          field "tabs" (List.map atom tabs);
        ]
    | Split { axis; children } ->
        (match children with
         | [] | [_] ->
             invalid (field_path path "children")
               "A split must contain at least two children"
         | _ -> ());
        let entries =
          List.mapi
            (fun index (weight, child) ->
              let at = child_path path index in
              if weight <= 0 then
                invalid (field_path at "weight") "Weight must be positive";
              S.List [atom (string_of_int weight); node at child])
            children
        in
        S.List [
          atom "split";
          field "axis" [atom (match axis with
            | Horizontal -> "horizontal"
            | Vertical -> "vertical")];
          field "children" entries;
        ]
  in
  S.to_string_hum
    (S.List [atom "layout"; field "version" [atom "2"]; node [] layout])
