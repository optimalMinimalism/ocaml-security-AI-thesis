open Translation_package

let require = function
  | Ok value -> value
  | Error e -> failwith e.message

let () =
  let t = create () in
  require (begin_import t {|{"version":1,"languages":[{"code":"it","fallback":"en"},{"code":"en","fallback":null}]}|});
  require (load_catalog t ~language:"it" {|{"saluto":{"type":"ref","key":"welcome"}}|});
  require (load_catalog t ~language:"en" {|{"welcome":{"type":"text","value":"Hello {name}"},"items":{"type":"plural","one":"One item","other":"{count} items"}}|});
  require (finalize t);
  print_endline (require (resolve t ~language:"it" ~key:"saluto" ~count:None ~params:["name", "Ada"]));
  print_endline (require (resolve t ~language:"it" ~key:"items" ~count:(Some 3) ~params:[]));
  require (begin_import t {|{"version":1,"languages":[{"code":"it","fallback":null}]}|});
  require (load_catalog t ~language:"it" {|{"broken":{"type":"ref","key":"missing"}}|});
  (match finalize t with Ok () -> failwith "Expected failure" | Error e -> Printf.printf "Import failed: %s\n" e.message);
  print_endline (require (resolve t ~language:"it" ~key:"saluto" ~count:None ~params:["name", "Ada"]));
  let manifest, catalogs = require (export t) in
  print_endline manifest;
  List.iter (fun (language, json) -> Printf.printf "%s: %s\n" language json) catalogs
