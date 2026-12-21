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
  sname : string;
  file : string;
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
let ipv4 s i = (byte s i, byte s (i + 1), byte s (i + 2), byte s (i + 3))

let parse payload =
  try
    let size = String.length payload in
    if size < 240 then fail size "Intestazione BOOTP o magic cookie troncati";
    if String.sub payload 236 4 <> "\x63\x82\x53\x63" then
      fail 236 "Magic cookie DHCP non valido";
    let hlen = byte payload 2 in
    if hlen > 16 then fail 2 "hlen maggiore di 16";
    let header = {
      op = byte payload 0; htype = byte payload 1; hlen;
      hops = byte payload 3; xid = u32 payload 4;
      secs = u16 payload 8; flags = u16 payload 10;
      ciaddr = ipv4 payload 12; yiaddr = ipv4 payload 16;
      siaddr = ipv4 payload 20; giaddr = ipv4 payload 24;
      chaddr = String.sub payload 28 hlen;
      sname = String.sub payload 44 64;
      file = String.sub payload 108 128;
    } in
    let read_area source start limit =
      let rec loop pos acc =
        if pos = limit then List.rev acc
        else
          let code = byte payload pos in
          if code = 0 then loop (pos + 1) acc
          else if code = 255 then List.rev acc
          else if pos + 1 >= limit then
            fail (pos + 1) "Lunghezza dell'opzione troncata"
          else
            let len = byte payload (pos + 1) in
            let data_start = pos + 2 in
            if len > limit - data_start then
              fail limit "Contenuto dell'opzione troncato"
            else
              let occurrence = {
                code; data = String.sub payload data_start len; source; offset = pos
              } in
              loop (data_start + len) (occurrence :: acc)
      in
      loop start []
    in
    let primary = read_area Options 240 size in
    let overload =
      List.fold_left (fun current occurrence ->
        if occurrence.code <> 52 then current
        else match current with
        | Some _ -> fail occurrence.offset "Option Overload duplicata nell'area options"
        | None ->
            if String.length occurrence.data <> 1 then
              fail (occurrence.offset + 1) "Option Overload deve essere lunga un byte";
            let value = byte occurrence.data 0 in
            if value < 1 || value > 3 then
              fail (occurrence.offset + 2) "Valore Option Overload non valido";
            Some value
      ) None primary
    in
    let bits = match overload with None -> 0 | Some x -> x in
    let file_options = if bits land 1 <> 0 then read_area File 108 236 else [] in
    let sname_options = if bits land 2 <> 0 then read_area Sname 44 108 else [] in
    let occurrences = primary @ file_options @ sname_options in
    let buffers = Array.make 256 None in
    let first_offsets = Array.make 256 None in
    let order = ref [] in
    List.iter (fun occurrence ->
      let buffer = match buffers.(occurrence.code) with
        | Some buffer -> buffer
        | None ->
            let buffer = Buffer.create 16 in
            buffers.(occurrence.code) <- Some buffer;
            first_offsets.(occurrence.code) <- Some occurrence.offset;
            order := occurrence.code :: !order;
            buffer
      in
      Buffer.add_string buffer occurrence.data
    ) occurrences;
    let concatenated = List.map (fun code ->
      match buffers.(code) with
      | Some buffer -> (code, Buffer.contents buffer)
      | None -> assert false
    ) (List.rev !order) in
    let get code = Option.map Buffer.contents buffers.(code) in
    let invalid_length code description =
      let offset = match first_offsets.(code) with Some x -> x | None -> assert false in
      fail offset description
    in
    let fixed code length description decode =
      match get code with
      | None -> None
      | Some data ->
          if String.length data <> length then invalid_length code description;
          Some (decode data)
    in
    let address_list code description =
      match get code with
      | None -> None
      | Some data ->
          let length = String.length data in
          if length = 0 || length mod 4 <> 0 then invalid_length code description;
          let rec collect pos acc =
            if pos = length then List.rev acc
            else collect (pos + 4) (ipv4 data pos :: acc)
          in
          Some (collect 0 [])
    in
    let typed = {
      message_type = fixed 53 1 "Lunghezza message type incompatibile" (fun s -> byte s 0);
      server_identifier = fixed 54 4 "Lunghezza server identifier incompatibile" (fun s -> ipv4 s 0);
      lease_time = fixed 51 4 "Lunghezza lease time incompatibile" (fun s -> u32 s 0);
      subnet_mask = fixed 1 4 "Lunghezza subnet mask incompatibile" (fun s -> ipv4 s 0);
      routers = address_list 3 "Lunghezza router incompatibile";
      domain_name_servers = address_list 6 "Lunghezza domain name server incompatibile";
    } in
    Ok { header; occurrences; concatenated; typed }
  with Invalid error -> Error error
