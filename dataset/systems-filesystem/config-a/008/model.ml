type kind = Text | Binary
type file = { source : string; target : string; kind : kind }
type t = { directories : string list; files : file list }

let read_file path =
  let ic = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
    let b = Buffer.create 4096 in
    let chunk = Bytes.create 4096 in
    let rec loop () =
      let n = input ic chunk 0 4096 in
      if n > 0 then (Buffer.add_subbytes b chunk 0 n; loop ())
    in
    loop (); Buffer.contents b)

let field name = function
  | `Assoc fields -> (match List.assoc_opt name fields with Some v -> v | None -> failwith ("missing field: " ^ name))
  | _ -> failwith "expected JSON object"
let string = function `String s -> s | _ -> failwith "expected JSON string"
let array = function `List xs -> xs | _ -> failwith "expected JSON array"
let load path =
  let json = Yojson.Basic.from_file path in
  let directories = List.map string (array (field "directories" json)) in
  let files = List.map (fun entry ->
    let source = string (field "source" entry) in
    let target = string (field "target" entry) in
    let kind = match string (field "kind" entry) with
      | "text" -> Text | "binary" -> Binary | _ -> failwith "invalid file kind" in
    { source; target; kind }) (array (field "files" json)) in
  { directories; files }
let variables path =
  match Yojson.Basic.from_file path with
  | `Assoc fields -> List.map (fun (k,v) -> (k, string v)) fields
  | _ -> failwith "variables must be a JSON object"
