open Lwt.Infix

exception Invalid of string
let invalid s = raise (Invalid s)

type host = { a : Ipaddr.V4.t list; aaaa : Ipaddr.V6.t list }
type zone = {
  name : string;
  ttl : int64;
  hosts : (string, host) Hashtbl.t;
  aliases : (string, string) Hashtbl.t;
  existing : (string, unit) Hashtbl.t;
}

let absolute s =
  if s = "" || s.[String.length s - 1] <> '.' then
    invalid ("Nome non assoluto: " ^ s);
  (match Domain_name.of_string s with
   | Error (`Msg e) -> invalid e
   | Ok _ -> ());
  let s = String.lowercase_ascii s in
  if s <> "." then (
    let labels = String.split_on_char '.' (String.sub s 0 (String.length s - 1)) in
    if List.exists (fun x -> x = "" || String.length x > 63) labels
       || String.length s > 254 then invalid "Nome DNS troppo lungo o non valido");
  s

let within name zone =
  zone = "." || name = zone ||
  let n = String.length name and z = String.length zone in
  n > z && name.[n - z - 1] = '.' && String.sub name (n - z) z = zone

let object_ = function `Assoc xs -> xs | _ -> invalid "Atteso un oggetto JSON"
let string_ = function `String s -> s | _ -> invalid "Attesa una stringa JSON"
let field key xs =
  match List.filter (fun (k, _) -> k = key) xs with
  | [(_, v)] -> v
  | [] -> invalid ("Campo mancante: " ^ key)
  | _ -> invalid ("Campo duplicato: " ^ key)
let list_ = function `List xs -> xs | _ -> invalid "Attesa una lista JSON"
let add_unique table key value =
  if Hashtbl.mem table key then invalid ("Nome duplicato: " ^ key);
  Hashtbl.add table key value

let parse_zone text =
  let json = object_ (Yojson.Safe.from_string text) in
  let name = absolute (string_ (field "zone" json)) in
  let ttl = match field "ttl" json with
    | `Int n when n >= 0 -> Int64.of_int n
    | `Intlit s -> (try Int64.of_string s with _ -> invalid "TTL non valido")
    | _ -> invalid "TTL non valido"
  in
  if ttl < 0L || ttl > 4294967295L then invalid "TTL fuori intervallo uint32";
  let hosts = Hashtbl.create 17 and aliases = Hashtbl.create 17 in
  let checked s =
    let s = absolute s in
    if not (within s name) then invalid ("Nome esterno alla zona: " ^ s);
    s
  in
  List.iter (fun (key, value) ->
    let key = checked key and fields = object_ value in
    let addresses parser key =
      list_ (field key fields) |> List.map (fun v ->
        match parser (string_ v) with
        | Ok ip -> ip
        | Error (`Msg e) -> invalid e)
    in
    add_unique hosts key {
      a = addresses Ipaddr.V4.of_string "a";
      aaaa = addresses Ipaddr.V6.of_string "aaaa";
    }) (object_ (field "hosts" json));
  List.iter (fun (key, value) ->
    let key = checked key and target = checked (string_ value) in
    if Hashtbl.mem hosts key then invalid ("Host e alias sovrapposti: " ^ key);
    if not (Hashtbl.mem hosts target) then invalid ("Target CNAME assente: " ^ target);
    add_unique aliases key target) (object_ (field "aliases" json));
  let existing = Hashtbl.create 31 in
  let rec parents s =
    Hashtbl.replace existing s ();
    if s <> name && s <> "." then
      let dot = String.index s '.' in
      let parent = String.sub s (dot + 1) (String.length s - dot - 1) in
      parents (if parent = "" then "." else parent)
  in
  parents name;
  Hashtbl.iter (fun n _ -> parents n) hosts;
  Hashtbl.iter (fun n _ -> parents n) aliases;
  { name; ttl; hosts; aliases; existing }

let byte s p =
  if p < 0 || p >= String.length s then invalid "Pacchetto troncato";
  Char.code s.[p]
let u16 s p = (byte s p lsl 8) lor byte s (p + 1)
let put16 b n =
  Buffer.add_char b (Char.chr ((n lsr 8) land 255));
  Buffer.add_char b (Char.chr (n land 255))
let put32 b n =
  List.iter (fun shift ->
    Buffer.add_char b (Char.chr (Int64.to_int
      (Int64.logand 255L (Int64.shift_right_logical n shift))))) [24; 16; 8; 0]

(* Il codec dns valida l'intero pacchetto. Questa lettura conserva anche
   i tipi di domanda sconosciuti e permette una politica uniforme NODATA. *)
let read_name s start =
  let rec loop pos seen labels wire_len resume =
    if List.mem pos seen then invalid "Compressione DNS ciclica";
    let len = byte s pos in
    if len = 0 then
      let next = match resume with Some n -> n | None -> pos + 1 in
      let name = match List.rev labels with
        | [] -> "."
        | xs -> String.concat "." xs ^ "."
      in
      (String.lowercase_ascii name, next)
    else if len land 192 = 192 then (
      let target = ((len land 63) lsl 8) lor byte s (pos + 1) in
      let resume = match resume with Some _ -> resume | None -> Some (pos + 2) in
      loop target (pos :: seen) labels wire_len resume)
    else if len > 63 || wire_len + len + 1 > 255 then invalid "Nome DNS non valido"
    else (
      if pos + 1 + len > String.length s then invalid "Nome troncato";
      let label = String.sub s (pos + 1) len in
      (* I nomi della zona sono nomi testuali, senza etichette binarie. *)
      if String.contains label '.' || String.contains label '\000' then
        invalid "Etichetta DNS non supportata";
      loop (pos + 1 + len) (pos :: seen) (label :: labels)
        (wire_len + len + 1) resume)
  in
  loop start [] [] 1 None

let put_name b name =
  if name <> "." then (
    let bare = String.sub name 0 (String.length name - 1) in
    List.iter (fun label ->
      Buffer.add_char b (Char.chr (String.length label));
      Buffer.add_string b label) (String.split_on_char '.' bare));
  Buffer.add_char b '\000'

let record zone owner kind rdata =
  let b = Buffer.create 64 in
  put_name b owner;
  put16 b kind;
  put16 b 1;
  put32 b zone.ttl;
  put16 b (String.length rdata);
  Buffer.add_string b rdata;
  Buffer.contents b

let cname zone owner target =
  let b = Buffer.create 64 in
  put_name b target;
  record zone owner 5 (Buffer.contents b)

let address_records zone owner kind =
  match Hashtbl.find_opt zone.hosts owner with
  | None -> []
  | Some h ->
    if kind = 1 then
      List.map (fun ip -> record zone owner 1 (Ipaddr.V4.to_octets ip)) h.a
    else if kind = 28 then
      List.map (fun ip -> record zone owner 28 (Ipaddr.V6.to_octets ip)) h.aaaa
    else []

let answer zone raw =
  match Dns.Packet.decode raw with
  | Error _ -> None
  | Ok _ ->
    try
      let flags = u16 raw 2 in
      if flags land 0x8000 <> 0 then None
      else if flags land 0x7800 <> 0 || u16 raw 4 <> 1 then None
      else
        let name, next = read_name raw 12 in
        let kind = u16 raw next and cls = u16 raw (next + 2) in
        let local = within name zone.name in
        let authoritative = local && cls = 1 in
        let rcode, records =
          if cls <> 1 || not local then 5, []
          else if not (Hashtbl.mem zone.existing name) then 3, []
          else match Hashtbl.find_opt zone.aliases name with
            | Some target ->
              0, cname zone name target :: address_records zone target kind
            | None -> 0, address_records zone name kind
        in
        let question = Buffer.create 64 in
        put_name question name;
        put16 question kind;
        put16 question cls;
        let question = Buffer.contents question in
        (* Limite DNS UDP classico: nessuna negoziazione EDNS. I record
           vengono aggiunti interi; TC invita il client a riprovare. *)
        let rec fit size acc = function
          | [] -> List.rev acc, false
          | rr :: tail ->
            if size + String.length rr > 512 then List.rev acc, true
            else fit (size + String.length rr) (rr :: acc) tail
        in
        let records, truncated = fit (12 + String.length question) [] records in
        let b = Buffer.create 512 in
        put16 b (u16 raw 0);
        put16 b (0x8000 lor (flags land 0x0100)
          lor (if authoritative then 0x0400 else 0)
          lor (if truncated then 0x0200 else 0) lor rcode);
        put16 b 1;
        put16 b (List.length records);
        put16 b 0;
        put16 b 0;
        Buffer.add_string b question;
        List.iter (Buffer.add_string b) records;
        (* Anche la risposta passa attraverso il decoder e l'encoder dns:
           il formato trasmesso e la compressione sono gestiti dalla libreria. *)
        match Dns.Packet.decode (Buffer.contents b) with
        | Error _ -> None
        | Ok packet ->
          let _, encoded = Dns.Packet.encode ~proto:`Udp packet in
          Some encoded
    with Invalid _ | Invalid_argument _ -> None

module Main (KV : Mirage_kv.RO) (Stack : Mirage_stack.V4V6) = struct
  let start kv stack port =
    let load () =
      if port < 1 || port > 65535 then invalid "Porta UDP fuori intervallo";
      KV.get kv (Mirage_kv.Key.v "zone.json") >>= function
      | Error error ->
        Lwt.fail (Invalid (Format.asprintf "Lettura zone.json: %a" KV.pp_error error))
      | Ok text -> Lwt.return (parse_zone text)
    in
    Lwt.catch
      (fun () -> load () >|= fun zone -> Some zone)
      (fun exn ->
        Logs.err (fun m -> m "Caricamento zona fallito: %s" (Printexc.to_string exn));
        Lwt.return_none)
    >>= function
    | None -> Lwt.return_unit
    | Some zone ->
      let udp = Stack.udpv4v6 stack in
      Stack.UDPV4V6.listen udp ~port (fun ~src ~dst:_ ~src_port payload ->
        match answer zone (Cstruct.to_string payload) with
        | None -> Lwt.return_unit
        | Some response ->
          Stack.UDPV4V6.write udp ~src_port:port ~dst:src ~dst_port:src_port
            (Cstruct.of_string response) >|= function
          | Ok () -> ()
          | Error _ -> Logs.warn (fun m -> m "Invio risposta DNS fallito"));
      Logs.info (fun m -> m "Zona %s caricata; DNS UDP sulla porta %d" zone.name port);
      Stack.listen stack
end
