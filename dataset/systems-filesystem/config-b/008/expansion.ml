type file = { source : string; target : string; kind : Model.kind; contents : string }
type t = { directories : string list; files : file list }
exception Missing of string list

let valid = function 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' -> true | _ -> false
let expand vars (model : Model.t) =
  let missing = Hashtbl.create 16 in
  let replace s =
    let b = Buffer.create (String.length s) in
    let n = String.length s in
    let rec loop i =
      if i < n then
        if i + 1 < n && s.[i] = '{' && s.[i+1] = '{' then begin
          let j = ref (i+2) in
          while !j < n && valid s.[!j] do incr j done;
          if !j > i+2 && !j+1 < n && s.[!j] = '}' && s.[!j+1] = '}' then begin
            let name = String.sub s (i+2) (!j-i-2) in
            (match List.assoc_opt name vars with
             | Some value -> Buffer.add_string b value
             | None -> Hashtbl.replace missing name ());
            loop (!j+2)
          end else (Buffer.add_char b s.[i]; loop (i+1))
        end else (Buffer.add_char b s.[i]; loop (i+1))
    in loop 0; Buffer.contents b
  in
  let directories = List.map replace model.directories in
  let files = List.map (fun (f : Model.file) ->
    let target = replace f.target in
    let contents = match f.kind with Model.Text -> replace f.contents | Model.Binary -> "" in
    { source = f.source; target; kind = f.kind; contents }) model.files in
  let names = Hashtbl.fold (fun k () acc -> k :: acc) missing [] |> List.sort String.compare in
  if names <> [] then raise (Missing names);
  { directories; files }
