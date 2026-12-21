open Exception_effects

let fail message = raise (Invalid_argument message)

let object_fields = function
  | `Assoc fields -> fields
  | _ -> fail "expected an object"

let field name fields =
  match List.assoc_opt name fields with
  | Some value -> value
  | None -> fail ("missing field: " ^ name)

let string = function
  | `String value -> value
  | _ -> fail "expected a string"

let list f = function
  | `List values -> List.map f values
  | _ -> fail "expected an array"

let rec expr json =
  let fields = object_fields json in
  match string (field "type" fields) with
  | "noop" -> Noop
  | "raise" -> Raise (string (field "name" fields))
  | "call" -> Call (string (field "procedure" fields))
  | "sequence" -> Sequence (list expr (field "children" fields))
  | "choice" -> Choice (list expr (field "children" fields))
  | "handle" ->
      let handler json =
        let fields = object_fields json in
        (string (field "name" fields), expr (field "body" fields))
      in
      Handle (expr (field "body" fields), list handler (field "handlers" fields))
  | kind -> fail ("unknown expression type: " ^ kind)

let procedure json : procedure =
  let fields = object_fields json in
  let declared =
    match List.assoc_opt "declared" fields with
    | None -> None
    | Some value -> Some (list string value)
  in
  { name = string (field "name" fields); body = expr (field "body" fields); declared }

let program json : program =
  let fields = object_fields json in
  { exceptions = list string (field "exceptions" fields);
    procedures = list procedure (field "procedures" fields) }

let json_strings values = `List (List.map (fun value -> `String value) values)

let json_report (report : report) =
  `List
    (List.map
       (fun (entry : procedure_report) ->
         let base = [ ("name", `String entry.name); ("inferred", json_strings entry.inferred) ] in
         let differences =
           match entry.undeclared, entry.declared_not_inferred with
           | Some a, Some b ->
               [ ("undeclared", json_strings a); ("declared_not_inferred", json_strings b) ]
           | None, None -> []
           | _ -> fail "inconsistent report"
         in
         `Assoc (base @ differences))
       report)

let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    let output = json_report (analyze (program input)) in
    Yojson.Basic.pretty_to_channel stdout output;
    output_char stdout '\n'
  with
  | Invalid_argument message ->
      prerr_endline ("Invalid program: " ^ message);
      exit 1
  | Yojson.Json_error message ->
      prerr_endline ("Invalid JSON: " ^ message);
      exit 1
