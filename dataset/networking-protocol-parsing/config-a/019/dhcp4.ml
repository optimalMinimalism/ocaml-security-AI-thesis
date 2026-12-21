type ipv4 = int * int * int * int

type source = Options | File | Sname

type header = {
  op : int;
  htype : int;
  hlen : int;
  hops : int;
  xid : int64;
  secs : int;
  flags : int;
  ciaddr : ipv4;
  yiaddr : ipv4;
  siaddr : ipv4;
  giaddr : ipv4;
  chaddr : string;
}

type occurrence = {
  code : int;
  data : string;
  source : source;
  offset : int;
}

type typed_options = {
  message_type : int option;
  server_identifier : ipv4 option;
  lease_time : int64 option;
  subnet_mask : ipv4 option;
  routers : ipv4 list option;
  domain_name_servers : ipv4 list option;
}

type packet = {
  header : header;
  occurrences : occurrence list;
  concatenated : (int * string) list;
  typed : typed_options;
}

type parse_error = { offset : int; description : string }

exception Invalid of parse_error

let fail offset description = raise (Invalid { offset; description })
let byte s i = Char.code s.[i]
let u16 s i = (byte s i lsl 8) lor byte s (i + 1)
let u32 s i =
  let open Int64 in
  logor (shift_left (of_int (byte s i)) 24)
    (logor (shift_left (of_int (byte s (i + 1))) 16)
       (logor (shift_left (of_int (byte s (i + 2))) 8)
          (of_int (byte s (i + 3)))))
let ip s i = (byte s i, byte s (i + 1), byte s (i + 2), byte s (i + 3))

let parse s =
  try
    let n = String.length s in
    if n < 240 then fail n "Truncated BOOTP header or DHCP magic cookie";
    if String.sub s 236 4 <> "\x63\x82\x53\x63" then
      fail 236 "Invalid DHCP magic cookie";
    let hlen = byte s 2 in
    if hlen > 16 then fail 2 "Hardware address length exceeds 16";
    let header = {
      op = byte s 0; htype = byte s 1; hlen; hops = byte s 3;
      xid = u32 s 4; secs = u16 s 8; flags = u16 s 10;
      ciaddr = ip s 12; yiaddr = ip s 16; siaddr = ip s 20;
      giaddr = ip s 24; chaddr = String.sub s 28 hlen;
    } in
    let read_area source start limit =
      let rec loop pos acc =
        if pos = limit then List.rev acc
        else
          let code = byte s pos in
          if code = 0 then loop (pos + 1) acc
          else if code = 255 then List.rev acc
          else if pos + 1 >= limit then fail pos "Truncated option length"
          else
            let len = byte s (pos + 1) in
            if len > limit - pos - 2 then fail pos "Truncated option data"
            else
              let occurrence = { code; data = String.sub s (pos + 2) len; source; offset = pos } in
              loop (pos + 2 + len) (occurrence :: acc)
      in loop start []
    in
    let main = read_area Options 240 n in
    let overload =
      match List.filter (fun o -> o.code = 52) main with
      | [] -> 0
      | [o] ->
          if String.length o.data <> 1 then fail o.offset "Option overload must contain one byte";
          let v = Char.code o.data.[0] in
          if v < 1 || v > 3 then fail (o.offset + 2) "Invalid option overload value";
          v
      | _ :: second :: _ -> fail second.offset "Duplicate option overload"
    in
    let file = if overload land 1 <> 0 then read_area File 108 236 else [] in
    let sname = if overload land 2 <> 0 then read_area Sname 44 108 else [] in
    let occurrences = main @ file @ sname in
    let buffers = Array.init 256 (fun _ -> Buffer.create 16) in
    let first = Array.make 256 None in
    List.iter (fun o ->
      if first.(o.code) = None then first.(o.code) <- Some o.offset;
      Buffer.add_string buffers.(o.code) o.data) occurrences;
    let concatenated =
      List.init 256 Fun.id
      |> List.filter_map (fun code ->
        match first.(code) with
        | None -> None
        | Some _ -> Some (code, Buffer.contents buffers.(code)))
    in
    let get code decode =
      match first.(code) with
      | None -> None
      | Some offset -> Some (decode offset (Buffer.contents buffers.(code)))
    in
    let exact len name decode offset data =
      if String.length data <> len then fail offset (name ^ " has an incompatible length");
      decode data
    in
    let address_list name offset data =
      let len = String.length data in
      if len = 0 || len mod 4 <> 0 then fail offset (name ^ " has an incompatible length");
      List.init (len / 4) (fun i -> ip data (i * 4))
    in
    let typed = {
      message_type = get 53 (exact 1 "Message type" (fun d -> byte d 0));
      server_identifier = get 54 (exact 4 "Server identifier" (fun d -> ip d 0));
      lease_time = get 51 (exact 4 "Lease time" (fun d -> u32 d 0));
      subnet_mask = get 1 (exact 4 "Subnet mask" (fun d -> ip d 0));
      routers = get 3 (address_list "Router");
      domain_name_servers = get 6 (address_list "Domain name server");
    } in
    Ok { header; occurrences; concatenated; typed }
  with Invalid error -> Error error
