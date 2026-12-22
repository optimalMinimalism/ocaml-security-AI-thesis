open Translation_package

let phase_name = function
  | Read -> "lettura"
  | Finalization -> "finalizzazione"
  | Resolution -> "risoluzione"

let describe e =
  Printf.sprintf "%s: %s (lingua=%s, chiave=%s)"
    (phase_name e.phase) e.message
    (Option.value ~default:"-" e.language)
    (Option.value ~default:"-" e.key)

let require = function
  | Ok value -> value
  | Error e -> failwith (describe e)

let manifest = {|{"version":1,"languages":[{"code":"it","fallback":"en"},{"code":"en","fallback":null}]}|}

let () =
  let package = create () in
  require (begin_import package manifest);
  (* Catalogs can arrive in either order. *)
  require (load_catalog package ~language:"en"
    {|{"welcome":{"type":"text","value":"Hello {name}"},"greeting":{"type":"ref","key":"welcome"},"items":{"type":"plural","one":"One item","other":"{count} items"}}|});
  require (load_catalog package ~language:"it" "{}");
  require (finalize package);
  let greeting () =
    require (resolve package ~language:"it" ~key:"greeting" ~count:None
      ~params:["name", "Ada"])
  in
  print_endline (greeting ());
  print_endline (require (resolve package ~language:"it" ~key:"items"
    ~count:(Some 3) ~params:["count", "ignored"]));
  require (begin_import package manifest);
  require (load_catalog package ~language:"it"
    {|{"broken":{"type":"ref","key":"missing"}}|});
  require (load_catalog package ~language:"en" "{}");
  (* The old package is available during loading. *)
  print_endline (greeting ());
  (match finalize package with
   | Error e -> Printf.printf "Importazione rifiutata: %s\n" (describe e)
   | Ok () -> failwith "Expected an unresolved reference");
  (* A failed finalization preserves both the old package and the import. *)
  print_endline (greeting ());
  let manifest, catalogs = require (export package) in
  Printf.printf "Manifesto attivo: %s\n" manifest;
  List.iter (fun (language, json) ->
    Printf.printf "%s: %s\n" language json
  ) catalogs
