module S = Sexplib.Sexp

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

type path_segment = Child of int | Field of string

type decode_error = {
  path : path_segment list;
  message : string;
}

exception Decode of decode_error

let fail path message = raise (Decode { path; message })
let field path name = path @ [Field name]

let string_of_decode_error error =
  let segment = function
    | Child i -> Printf.sprintf "[%d]" i
    | Field name -> "." ^ name
  in
  "$" ^ String.concat "" (List.map segment error.path)
  ^ ": " ^ error.message

let atom path = function
  | S.Atom value -> value
  | S.List _ -> fail path "Atteso un atomo"

(* Conserva i valori grezzi: tabs e children sono campi a più valori. *)
let collect_fields path allowed items =
  let rec loop seen = function
    | [] -> seen
    | S.List (S.Atom name :: values) :: rest ->
        let p = field path name in
        if not (List.mem name allowed) then
          fail p "Campo sconosciuto";
        if List.mem_assoc name seen then
          fail p "Campo ripetuto";
        loop ((name, values) :: seen) rest
    | _ :: _ -> fail path "Atteso un campo della forma (nome valore ...)"
  in
  loop [] items

let required path name fields =
  match List.assoc_opt name fields with
  | Some values -> values
  | None -> fail (field path name) "Campo obbligatorio assente"

let single path = function
  | [value] -> value
  | _ -> fail path "Atteso esattamente un valore"

let required_single path name fields =
  single (field path name) (required path name fields)

let boolean path value =
  match atom path value with
  | "true" -> true
  | "false" -> false
  | _ -> fail path "Atteso true oppure false"

let positive_weight path value =
  let text = atom path value in
  let rec digits i =
    if i = String.length text then true
    else
      match text.[i] with
      | '0' .. '9' -> digits (i + 1)
      | _ -> false
  in
  if text = "" || not (digits 0) then
    fail path "Atteso un intero decimale positivo";
  match int_of_string_opt text with
  | Some n when n > 0 -> n
  | _ -> fail path "Peso non positivo o fuori dall'intervallo degli interi OCaml"

let rec decode_node version path = function
  | S.List (S.Atom "panel" :: items) ->
      let fields = collect_fields path ["id"; "title"; "open"; "tabs"] items in
      let id = atom (field path "id") (required_single path "id" fields) in
      let title = atom (field path "title") (required_single path "title" fields) in
      let open_ =
        match List.assoc_opt "open" fields with
        | None when version = 1 -> true
        | None -> fail (field path "open") "Campo obbligatorio assente"
        | Some values -> boolean (field path "open") (single (field path "open") values)
      in
      let tabs_path = field path "tabs" in
      let tabs =
        List.mapi
          (fun i value -> atom (tabs_path @ [Child i]) value)
          (required path "tabs" fields)
      in
      Panel { id; title; open_; tabs }
  | S.List (S.Atom "split" :: items) ->
      let fields = collect_fields path ["axis"; "children"] items in
      let axis_path = field path "axis" in
      let axis =
        match atom axis_path (required_single path "axis" fields) with
        | "horizontal" -> Horizontal
        | "vertical" -> Vertical
        | _ -> fail axis_path "Atteso horizontal oppure vertical"
      in
      let children_path = field path "children" in
      let values = required path "children" fields in
      (match values with
       | [] | [_] -> fail children_path "Una divisione richiede almeno due figli"
       | _ -> ());
      let children =
        List.mapi
          (fun i value ->
            let child_path = children_path @ [Child i] in
            match value with
            | S.List [weight; node] ->
                let weight = positive_weight (field child_path "weight") weight in
                let node = decode_node version child_path node in
                (weight, node)
            | _ -> fail child_path "Attesa una coppia (WEIGHT NODE)")
          values
      in
      Split { axis; children }
  | _ -> fail (field path "node") "Atteso un nodo panel oppure split"

let decode_document = function
  | S.List (S.Atom "layout" :: items) ->
      let rec collect version node = function
        | [] -> (version, node)
        | S.List (S.Atom "version" :: values) :: rest ->
            if Option.is_some version then
              fail [Field "version"] "Campo ripetuto";
            let value = single [Field "version"] values in
            collect (Some value) node rest
        | (S.List (S.Atom ("panel" | "split") :: _) as value) :: rest ->
            if Option.is_some node then
              fail [Field "node"] "Nodo radice ripetuto";
            collect version (Some value) rest
        | S.List (S.Atom name :: _) :: _ ->
            fail [Field name] "Campo o tipo di nodo sconosciuto"
        | _ :: _ -> fail [] "Elemento del documento non valido"
      in
      let version, node = collect None None items in
      let version =
        match version with
        | None -> fail [Field "version"] "Campo obbligatorio assente"
        | Some value ->
            match atom [Field "version"] value with
            | "1" -> 1
            | "2" -> 2
            | _ -> fail [Field "version"] "Versione non supportata: atteso 1 oppure 2"
      in
      let node =
        match node with
        | Some value -> value
        | None -> fail [Field "node"] "Nodo radice assente"
      in
      decode_node version [] node
  | _ -> fail [] "Atteso un documento (layout (version N) NODE)"

let decode text =
  let parsed =
    try Ok (S.scan_sexps (Lexing.from_string text)) with
    | exn ->
        Error {
          path = [Field "document"];
          message = "Sintassi S-expression non valida: " ^ Printexc.to_string exn;
        }
  in
  match parsed with
  | Error error -> Error error
  | Ok [document] ->
      (try Ok (decode_document document) with Decode error -> Error error)
  | Ok _ ->
      Error {
        path = [Field "document"];
        message = "Attesa esattamente una S-expression";
      }

let encode layout =
  let a value = S.Atom value in
  let f name values = S.List (a name :: values) in
  let rec node = function
    | Panel { id; title; open_; tabs } ->
        S.List [
          a "panel";
          f "id" [a id];
          f "title" [a title];
          f "open" [a (string_of_bool open_)];
          f "tabs" (List.map a tabs);
        ]
    | Split { axis; children } ->
        (match children with
         | [] | [_] -> invalid_arg "Layout_sexp.encode: una divisione richiede almeno due figli"
         | _ -> ());
        let children =
          List.map
            (fun (weight, child) ->
              if weight <= 0 then
                invalid_arg "Layout_sexp.encode: peso non positivo";
              S.List [a (string_of_int weight); node child])
            children
        in
        S.List [
          a "split";
          f "axis" [a (match axis with Horizontal -> "horizontal" | Vertical -> "vertical")];
          f "children" children;
        ]
  in
  S.to_string (S.List [a "layout"; f "version" [a "2"]; node layout])
