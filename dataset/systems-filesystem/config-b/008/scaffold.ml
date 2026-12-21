let emit json = print_endline (Yojson.Basic.to_string json)
let error operation message summary =
  emit (`Assoc ["error", `Assoc ["operation", `String operation; "message", `String message]; "summary", Writer.json summary]);
  exit 1
let () =
  if Array.length Sys.argv <> 5 then
    error "arguments" "usage: scaffold MANIFEST DESTINATION skip|overwrite VARIABLES.json" (Writer.empty ());
  try
    let policy = match Sys.argv.(3) with
      | "skip" -> Writer.Skip | "overwrite" -> Writer.Overwrite
      | _ -> error "arguments" "policy must be skip or overwrite" (Writer.empty ()) in
    let vars = Model.variables Sys.argv.(4) in
    let model = Model.load Sys.argv.(1) in
    let expanded = Expansion.expand vars model in
    emit (Writer.json (Writer.run Sys.argv.(2) policy expanded))
  with
  | Model.Error (operation, message) -> error operation message (Writer.empty ())
  | Expansion.Missing names ->
    emit (`Assoc ["error", `Assoc ["operation", `String "expand"; "message", `String "missing variables"; "missing", `List (List.map (fun s -> `String s) names)]; "summary", Writer.json (Writer.empty ())]); exit 1
  | Writer.Error (operation, message, summary) -> error operation message summary
  | Sys_error message -> error "filesystem" message (Writer.empty ())
