open Text_archive

let stats_json s = `Assoc ["id", `String s.id; "expected", `Int s.expected; "completed", `Int s.completed; "failed", `Int s.failed; "pending", `Int s.pending]
let state_json = function Inactive -> `Assoc ["state", `String "inactive"] | Preparing s -> `Assoc ["state", `String "preparing"; "stats", stats_json s] | Ready s -> `Assoc ["state", `String "ready"; "stats", stats_json s]
let hit_json h = `Assoc ["path", `String h.path; "line", `Int h.line; "counts", `Assoc (List.map (fun (w,n) -> w, `Int n) h.counts)]
let output = function
  | Ok j -> print_endline (Yojson.Safe.to_string j)
  | Error e -> prerr_endline (Yojson.Safe.to_string (`Assoc ["error", `String e])); exit 1
let unit_result r = Result.map (fun () -> `Assoc ["ok", `Bool true]) r
let state_result r = Result.map state_json r
let usage = "Uso: main init DOCUMENTI ARCHIVIO | begin-update ARCHIVIO | step ARCHIVIO LIMITE | status ARCHIVIO | retry ARCHIVIO | publish ARCHIVIO | cancel ARCHIVIO | search ARCHIVIO all|any PAROLA..."
let () =
  let args = Array.to_list Sys.argv |> List.tl in
  let result = match args with
    | ["init"; documents; archive] -> unit_result (init ~documents ~archive)
    | ["begin-update"; archive] -> state_result (begin_update ~archive)
    | ["step"; archive; n] -> (match int_of_string_opt n with Some limit -> state_result (step ~archive ~limit) | None -> Error "Limite non valido")
    | ["status"; archive] -> state_result (status ~archive)
    | ["retry"; archive] -> state_result (retry ~archive)
    | ["publish"; archive] -> unit_result (publish ~archive)
    | ["cancel"; archive] -> unit_result (cancel ~archive)
    | "search" :: archive :: mode :: words ->
      (match mode with
       | "all" | "any" -> Result.map (fun hits -> `List (List.map hit_json hits)) (search ~archive ~mode:(if mode = "all" then All else Any) ~words)
       | _ -> Error "Modalità consentite: all, any")
    | _ -> Error usage in
  output result
