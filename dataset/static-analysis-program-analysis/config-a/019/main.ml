open Exception_effects
open Yojson.Basic.Util

let field name json = member name json
let strings json = List.map to_string (to_list json)

let rec parse_expr json =
  match field "type" json |> to_string with
  | "noop" -> Noop
  | "raise" -> Raise (field "name" json |> to_string)
  | "call" -> Call (field "procedure" json |> to_string)
  | "sequence" -> Sequence (field "children" json |> to_list |> List.map parse_expr)
  | "choice" -> Choice (field "children" json |> to_list |> List.map parse_expr)
  | "handle" ->
      let body = parse_expr (field "body" json) in
      let handlers =
        field "handlers" json |> to_list
        |> List.map (fun h -> (field "name" h |> to_string, parse_expr (field "body" h)))
      in
      Handle (body, handlers)
  | kind -> invalid_arg ("unknown expression type: " ^ kind)

let parse_procedure json =
  let declared =
    match json |> to_assoc |> List.assoc_opt "declared" with
    | None -> None
    | Some value -> Some (strings value)
  in
  { name = field "name" json |> to_string;
    body = parse_expr (field "body" json);
    declared }

let parse_program json =
  { exceptions = field "exceptions" json |> strings;
    procedures = field "procedures" json |> to_list |> List.map parse_procedure }

let json_strings names = `List (List.map (fun s -> `String s) names)

let json_report (item : procedure_report) =
  let fields = ["name", `String item.name; "inferred", json_strings item.inferred] in
  match item.undeclared, item.declared_not_inferred with
  | Some a, Some b ->
      `Assoc (fields @ ["undeclared", json_strings a; "declared_not_inferred", json_strings b])
  | None, None -> `Assoc fields
  | _ -> assert false

let () =
  try
    let program = Yojson.Basic.from_channel stdin |> parse_program in
    let report = analyze program |> List.map json_report in
    Yojson.Basic.to_channel stdout (`List report);
    output_char stdout '\n'
  with
  | Yojson.Json_error message | Invalid_argument message | Type_error (message, _) ->
      prerr_endline ("Invalid input: " ^ message); exit 1
  | Not_found -> prerr_endline "Invalid input: unknown procedure"; exit 1
