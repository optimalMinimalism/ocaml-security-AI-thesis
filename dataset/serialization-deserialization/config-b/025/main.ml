open Translation_package

let show_error e =
  let phase = match e.phase with
    | Reading -> "lettura"
    | Finalization -> "finalizzazione"
    | Resolution -> "risoluzione"
  in
  Printf.sprintf "%s: %s (lingua=%s, chiave=%s)" phase e.message
    (Option.value ~default:"-" e.language)
    (Option.value ~default:"-" e.key)

let require = function
  | Ok value -> value
  | Error e -> failwith (show_error e)

let manifest = {|{"version":1,"languages":[{"code":"it","fallback":"en"},{"code":"en","fallback":null}]}|}

let () =
  let t = create () in
  require (begin_import t manifest);
  (* Cataloghi caricati in ordine diverso dal manifesto. *)
  require (load_catalog t ~language:"en" {|{
    "welcome":{"type":"text","value":"Hello {name}"},
    "greeting":{"type":"ref","key":"welcome"},
    "items":{"type":"plural","one":"One item","other":"{count} items"}
  }|});
  require (load_catalog t ~language:"it" {|{
    "welcome":{"type":"text","value":"Ciao {name}"}
  }|});
  require (finalize t);
  let greeting () =
    require (resolve t ~language:"it" ~key:"greeting" ~count:None
      ~params:["name", "Ada"])
  in
  (* Il riferimento trovato in en riparte da en, non da it. *)
  print_endline (greeting ());
  print_endline (require (resolve t ~language:"it" ~key:"items"
    ~count:(Some 3) ~params:["count", "ignorato"]));
  require (begin_import t manifest);
  require (load_catalog t ~language:"it" "{}");
  require (load_catalog t ~language:"en"
    {|{"broken":{"type":"ref","key":"missing"}}|});
  (* Durante il caricamento il pacchetto precedente resta attivo. *)
  print_endline (greeting ());
  (match finalize t with
   | Error e -> print_endline (show_error e)
   | Ok () -> failwith "Finalizzazione inaspettatamente riuscita");
  print_endline (greeting ());
  let manifest, catalogs = require (export t) in
  print_endline manifest;
  List.iter (fun (language, json) -> Printf.printf "%s: %s\n" language json) catalogs
