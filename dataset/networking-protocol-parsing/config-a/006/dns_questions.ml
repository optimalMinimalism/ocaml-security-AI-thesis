type header = {
  id : int;
  flags : int;
  qdcount : int;
  ancount : int;
  nscount : int;
  arcount : int;
}

type question = {
  name : string list;
  qtype : int;
  qclass : int;
}

type message = {
  header : header;
  questions : question list;
  final_offset : int;
}

type error_reason =
  | Incomplete_data
  | Unsupported_label
  | Cyclic_reference

type parse_error = {
  offset : int;
  reason : error_reason;
}

exception Parse_error of parse_error

let parse data =
  let length = String.length data in
  let fail offset reason = raise (Parse_error { offset; reason }) in
  let byte offset =
    if offset >= length then fail offset Incomplete_data;
    Char.code data.[offset]
  in
  let u16 offset =
    let hi = byte offset in
    let lo = byte (offset + 1) in
    (hi lsl 8) lor lo
  in
  let name start =
    let visited = Hashtbl.create 16 in
    let rec loop pos return_offset labels =
      if Hashtbl.mem visited pos then fail pos Cyclic_reference;
      Hashtbl.add visited pos ();
      let first = byte pos in
      match first land 0xc0 with
      | 0x00 ->
          if first = 0 then
            let next = match return_offset with Some n -> n | None -> pos + 1 in
            (List.rev labels, next)
          else begin
            let label_start = pos + 1 in
            if first > length - label_start then fail length Incomplete_data;
            let label = String.sub data label_start first in
            loop (label_start + first) return_offset (label :: labels)
          end
      | 0xc0 ->
          let second = byte (pos + 1) in
          let target = ((first land 0x3f) lsl 8) lor second in
          let return_offset =
            match return_offset with Some _ -> return_offset | None -> Some (pos + 2)
          in
          loop target return_offset labels
      | _ -> fail pos Unsupported_label
    in
    loop start None []
  in
  try
    let id = u16 0 in
    let flags = u16 2 in
    let qdcount = u16 4 in
    let ancount = u16 6 in
    let nscount = u16 8 in
    let arcount = u16 10 in
    let header = { id; flags; qdcount; ancount; nscount; arcount } in
    let rec read_questions remaining offset acc =
      if remaining = 0 then
        { header; questions = List.rev acc; final_offset = offset }
      else
        let decoded_name, next = name offset in
        let qtype = u16 next in
        let qclass = u16 (next + 2) in
        let question = { name = decoded_name; qtype; qclass } in
        read_questions (remaining - 1) (next + 4) (question :: acc)
    in
    Ok (read_questions qdcount 12 [])
  with Parse_error error -> Error error
