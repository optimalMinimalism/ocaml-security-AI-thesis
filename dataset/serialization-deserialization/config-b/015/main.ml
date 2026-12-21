open Translation_package

let phase_name = function
  | Reading -> "reading"
  | Finalization -> "finalization"
  | Resolution -> "resolution"

let show_error e =
  Printf.sprintf "%s: %s%s%s" (phase_name e.phase) e.message
    (match e.language with None -> "" | Some s -> " language=" ^ s)
    (match e.key with None -> "" | Some s -> " key=" ^ s)

let require = function
  | Ok x -> x
  | Error e -> failwith (show_error e)

let () =
  (* Install dependencies: opam install dune yojson. Run: dune exec ./main.exe *)
  let t = create () in
  require (begin_import t {|{"version":1,"languages":[{"code":"it","fallback":"en"},{"code":"en","fallback":null}]}|});
  require (load_catalog t ~language:"it" {|{"saluto":{"type":"ref","key":"welcome"}}|});
  require (load_catalog t ~language:"en" {|{"welcome":{"type":"text","value":"Hello {name}"},"items":{"type":"plural","one":"One item","other":"{count} items"}}|});
  require (finalize t);
  let resolve key count params =
    require (Translation_package.resolve t ~language:"it" ~key ~count ~params)
  in
  print_endline (resolve "saluto" None [("name", "Ada")]);
  print_endline (resolve "items" (Some 3) []);
  require (begin_import t {|{"version":1,"languages":[{"code":"it","fallback":null}]}|});
  require (load_catalog t ~language:"it" {|{"saluto":{"type":"ref","key":"missing"}}|});
  (match finalize t with
   | Ok () -> failwith "Expected finalization failure"
   | Error e -> print_endline (show_error e));
  print_endline (resolve "saluto" None [("name", "Ada")]);
  let manifest, catalogs = require (export t) in
  print_endline manifest;
  List.iter (fun (language, json) -> Printf.printf "%s: %s\n" language json) catalogs
