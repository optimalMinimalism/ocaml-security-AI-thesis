type kind = Text | Binary
type file = { source : string; target : string; kind : kind; contents : string }
type t = { directories : string list; files : file list }
exception Error of string * string

let read path =
  try
    let ic = open_in_bin path in
    Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () ->
      let b = Buffer.create 4096 in
      let chunk = Bytes.create 4096 in
      let rec loop () =
        match input ic chunk 0 4096 with
        | 0 -> Buffer.contents b
        | n -> Buffer.add_subbytes b chunk 0 n; loop ()
      in loop ())
  with Sys_error s -> raise (Error ("read " ^ path, s))

let json path =
  let s = read path in
  try Yojson.Basic.from_string s
  with Yojson.Json_error s -> raise (Error ("parse " ^ path, s))

let invalid s = raise (Error ("validate", s))
let object_ = function `Assoc xs -> xs | _ -> invalid "expected object"
let field name xs = match List.assoc_opt name xs with Some x -> x | None -> invalid ("missing field: " ^ name)
let string = function `String s -> s | _ -> invalid "expected string"
let array = function `List xs -> xs | _ -> invalid "expected array"

let variables path =
  let xs = object_ (json path) in
  let seen = Hashtbl.create 16 in
  List.map (fun (k,v) ->
    if Hashtbl.mem seen k then invalid ("duplicate variable: " ^ k);
    Hashtbl.add seen k (); (k, string v)) xs

let load path =
  let root = Filename.dirname path in
  let obj = object_ (json path) in
  let directories = List.map string (array (field "directories" obj)) in
  let files = List.map (fun item ->
    let o = object_ item in
    let source = string (field "source" o) in
    if not (Filename.is_relative source) then invalid ("absolute source: " ^ source);
    let target = string (field "target" o) in
    let kind = match string (field "kind" o) with
      | "text" -> Text | "binary" -> Binary | s -> invalid ("invalid kind: " ^ s) in
    let contents = match kind with Text -> read (Filename.concat root source) | Binary -> "" in
    { source = Filename.concat root source; target; kind; contents }
  ) (array (field "files" obj)) in
  { directories; files }
