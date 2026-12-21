type document = { name : string; content : string }

type fragment = Literal of string | Copy of string * int * int

type source_position = {
  name : string;
  offset : int;
  line : int;
  column : int;
}

type error =
  | Duplicate_document of string
  | Document_not_found of string
  | Invalid_copy_range of { name : string; start_offset : int; end_offset : int; length : int }
  | Generated_offset_out_of_bounds of { offset : int; length : int }
  | Source_offset_out_of_bounds of { name : string; offset : int; length : int }
  | Unmapped of int

type mapping = {
  generated_start : int;
  source_start : int;
  source_end : int;
  document : document;
}

type t = {
  text : string;
  documents : (string, document) Hashtbl.t;
  mappings : mapping list;
}

let build documents fragments =
  let table = Hashtbl.create (List.length documents) in
  let rec add_documents = function
    | [] -> Ok ()
    | doc :: rest ->
        if Hashtbl.mem table doc.name then Error (Duplicate_document doc.name)
        else (Hashtbl.add table doc.name doc; add_documents rest)
  in
  match add_documents documents with
  | Error error -> Error error
  | Ok () ->
      let buffer = Buffer.create 128 in
      let rec add_fragments mappings = function
        | [] -> Ok { text = Buffer.contents buffer; documents = table; mappings = List.rev mappings }
        | Literal text :: rest ->
            Buffer.add_string buffer text;
            add_fragments mappings rest
        | Copy (name, start_offset, end_offset) :: rest ->
            match Hashtbl.find_opt table name with
            | None -> Error (Document_not_found name)
            | Some document ->
                let length = String.length document.content in
                if start_offset < 0 || end_offset < start_offset || end_offset > length then
                  Error (Invalid_copy_range { name; start_offset; end_offset; length })
                else
                  let generated_start = Buffer.length buffer in
                  Buffer.add_substring buffer document.content start_offset (end_offset - start_offset);
                  let mappings =
                    if start_offset = end_offset then mappings
                    else { generated_start; source_start = start_offset; source_end = end_offset; document } :: mappings
                  in
                  add_fragments mappings rest
      in
      add_fragments [] fragments

let generated_text map = map.text

let to_source map offset =
  let length = String.length map.text in
  if offset < 0 || offset >= length then
    Error (Generated_offset_out_of_bounds { offset; length })
  else
    let rec find = function
      | [] -> Error (Unmapped offset)
      | mapping :: rest ->
          let delta = offset - mapping.generated_start in
          if delta >= 0 && delta < mapping.source_end - mapping.source_start then
            let source_offset = mapping.source_start + delta in
            let line = ref 1 and column = ref 1 in
            for i = 0 to source_offset - 1 do
              if mapping.document.content.[i] = '\n' then (incr line; column := 1)
              else incr column
            done;
            Ok { name = mapping.document.name; offset = source_offset; line = !line; column = !column }
          else find rest
    in
    find map.mappings

let to_generated map name offset =
  match Hashtbl.find_opt map.documents name with
  | None -> Error (Document_not_found name)
  | Some document ->
      let length = String.length document.content in
      if offset < 0 || offset >= length then
        Error (Source_offset_out_of_bounds { name; offset; length })
      else
        let rec collect acc = function
          | [] -> Ok (List.rev acc)
          | mapping :: rest ->
              if mapping.document.name = name && offset >= mapping.source_start && offset < mapping.source_end then
                collect ((mapping.generated_start + offset - mapping.source_start) :: acc) rest
              else collect acc rest
        in
        collect [] map.mappings
