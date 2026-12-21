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
  | Incomplete of string
  | Unsupported_label of int
  | Compression_cycle

type parse_error = {
  offset : int;
  reason : error_reason;
}

exception Parse_error of parse_error

let parse data =
  let length = String.length data in
  let fail offset reason = raise (Parse_error { offset; reason }) in
  let require offset count description =
    if offset < 0 || offset > length || count > length - offset then
      fail offset (Incomplete description)
  in
  let byte offset = Char.code data.[offset] in
  let u16 offset description =
    require offset 2 description;
    (byte offset lsl 8) lor byte (offset + 1)
  in
  let read_name start =
    let visited = Hashtbl.create 16 in
    let rec loop pos return_offset labels =
      if Hashtbl.mem visited pos then fail pos Compression_cycle;
      Hashtbl.add visited pos ();
      require pos 1 "name label or compression pointer";
      let first = byte pos in
      match first land 0xc0 with
      | 0x00 ->
          if first = 0 then
            let next = match return_offset with Some n -> n | None -> pos + 1 in
            (List.rev labels, next)
          else begin
            require (pos + 1) first "label bytes";
            let label = String.sub data (pos + 1) first in
            loop (pos + 1 + first) return_offset (label :: labels)
          end
      | 0xc0 ->
          require pos 2 "compression pointer";
          let target = ((first land 0x3f) lsl 8) lor byte (pos + 1) in
          let return_offset =
            match return_offset with Some _ -> return_offset | None -> Some (pos + 2)
          in
          loop target return_offset labels
      | _ -> fail pos (Unsupported_label first)
    in
    loop start None []
  in
  try
    require 0 12 "DNS header";
    let header = {
      id = u16 0 "identifier";
      flags = u16 2 "flags";
      qdcount = u16 4 "question count";
      ancount = u16 6 "answer count";
      nscount = u16 8 "authority count";
      arcount = u16 10 "additional count";
    } in
    let rec read_questions remaining offset acc =
      if remaining = 0 then
        { header; questions = List.rev acc; final_offset = offset }
      else
        let name, after_name = read_name offset in
        let qtype = u16 after_name "QTYPE" in
        let qclass = u16 (after_name + 2) "QCLASS" in
        let question = { name; qtype; qclass } in
        read_questions (remaining - 1) (after_name + 4) (question :: acc)
    in
    Ok (read_questions header.qdcount 12 [])
  with Parse_error error -> Error error
