open Lwt.Infix

module Names = Map.Make (String)

exception Invalid_zone of string
let invalid fmt = Printf.ksprintf (fun s -> raise (Invalid_zone s)) fmt

type host = { a : string list; aaaa : string list }
type zone = {
  origin : string;
  ttl : int32;
  hosts : host Names.t;
  aliases : string Names.t;
}

let absolute_name s =
  let n = String.length s in
  if n = 0 || s.[n - 1] <> '.' then invalid "nome non assoluto: %s" s;
  if n > 254 then invalid "nome troppo lungo: %s" s;
  (match Domain_name.of_string s with
   | Error (`Msg e) -> invalid "nome %s: %s" s e
   | Ok _ -> ());
  if s <> "." then (
    let body = String.sub s 0 (n - 1) in
    List.iter (fun label ->
      if String.length label = 0 || String.length label > 63 then
        invalid "etichetta non valida: %s" s;
      String.iter (fun c ->
        let k = Char.code c in
        if k <= 32 || k >= 127 || c = '\\' then
          invalid "carattere non supportato nel nome: %s" s) label)
      (String.split_on_char '.' body));
  String.lowercase_ascii s

let in_zone origin name =
  origin = "." || name = origin ||
  let n = String.length name and m = String.length origin in
  n > m && name.[n - m - 1] = '.' && String.sub name (n - m) m = origin

let object_fields context = function
  | `Assoc fields ->
      let seen = Hashtbl.create 8 in
      List.iter (fun (k, _) ->
        if Hashtbl.mem seen k then invalid "%s: chiave duplicata %s" context k;
        Hashtbl.add seen k ()) fields;
      fields
  | _ -> invalid "%s: oggetto JSON atteso" context

let require fields key =
  match List.assoc_opt key fields with
  | Some v -> v
  | None -> invalid "campo mancante: %s" key

let string = function `String s -> s | _ -> invalid "stringa JSON attesa"

let addresses family parse = function
  | `List values -> List.map (fun v ->
      let s = string v in
      match parse s with
      | Ok octets -> octets
      | Error (`Msg e) -> invalid "%s %s: %s" family s e) values
  | _ -> invalid "%s: lista JSON attesa" family

let load_json text =
  let fields = object_fields "zona" (Yojson.Safe.from_string text) in
  let origin = absolute_name (string (require fields "zone")) in
  let ttl64 = match require fields "ttl" with
    | `Int n -> Int64.of_int n
    | `Intlit s -> (try Int64.of_string s with _ -> invalid "TTL non valido")
    | _ -> invalid "TTL intero atteso"
  in
  if ttl64 < 0L || ttl64 > 4294967295L then invalid "TTL fuori intervallo uint32";
  let ttl = Int64.to_int32 ttl64 in
  let check_name s =
    let n = absolute_name s in
    if not (in_zone origin n) then invalid "nome esterno alla zona: %s" s;
    n
  in
  let hosts = List.fold_left (fun acc (name, value) ->
    let name = check_name name in
    if Names.mem name acc then invalid "host duplicato: %s" name;
    let f = object_fields name value in
    let a = addresses "A" (fun s ->
      Result.map Ipaddr.V4.to_octets (Ipaddr.V4.of_string s)) (require f "a") in
    let aaaa = addresses "AAAA" (fun s ->
      Result.map Ipaddr.V6.to_octets (Ipaddr.V6.of_string s)) (require f "aaaa") in
    Names.add name { a; aaaa } acc)
    Names.empty (object_fields "hosts" (require fields "hosts"))
  in
  let aliases = List.fold_left (fun acc (name, value) ->
    let name = check_name name in
    let target = check_name (string value) in
    if name = origin then invalid "l'apice non puo essere un CNAME";
    if Names.mem name hosts || Names.mem name acc then
      invalid "alias duplicato o in conflitto: %s" name;
    if not (Names.mem target hosts) then
      invalid "destinazione non canonica: %s" target;
    Names.add name target acc)
    Names.empty (object_fields "aliases" (require fields "aliases"))
  in
  { origin; ttl; hosts; aliases }

(* Il codec dns valida i messaggi in ingresso e codifica quelli in uscita.
   La rappresentazione wire intermedia evita dipendenze dalle GADT dei RR.
   I nomi delle risposte non usano compressione; il codec puo ricodificarli. *)
let u16 s p = (Char.code s.[p] lsl 8) lor Char.code s.[p + 1]
let put16 b n =
  Buffer.add_char b (Char.chr ((n lsr 8) land 255));
  Buffer.add_char b (Char.chr (n land 255))
let put32 b n =
  List.iter (fun shift ->
    Buffer.add_char b (Char.chr (Int32.to_int
      (Int32.logand (Int32.shift_right_logical n shift) 255l)))) [24; 16; 8; 0]

exception Bad_packet

let read_name s start =
  let len = String.length s in
  let rec loop p seen budget labels finish =
    if budget = 0 || p < 0 || p >= len || List.mem p seen then raise Bad_packet;
    let c = Char.code s.[p] in
    if c = 0 then
      let name = match List.rev labels with
        | [] -> "."
        | xs -> String.concat "." xs ^ "."
      in
      if String.length name > 254 then raise Bad_packet;
      name, (match finish with Some n -> n | None -> p + 1)
    else if c land 192 = 192 then (
      if p + 1 >= len then raise Bad_packet;
      let target = ((c land 63) lsl 8) lor Char.code s.[p + 1] in
      if target >= p then raise Bad_packet;
      loop target (p :: seen) (budget - 1) labels
        (match finish with Some _ -> finish | None -> Some (p + 2)))
    else if c land 192 <> 0 || p + c + 1 > len then raise Bad_packet
    else
      let label = String.sub s (p + 1) c in
      (* Questa zona usa nomi testuali semplici: non confondere un punto
         contenuto in un'etichetta wire con un separatore di etichette. *)
      String.iter (fun ch ->
        if ch = '.' || ch = '\\' || Char.code ch <= 32 || Char.code ch >= 127
        then raise Bad_packet) label;
      loop (p + c + 1) (p :: seen) (budget - 1) (label :: labels) finish
  in
  loop start [] 256 [] None

let put_name b name =
  if name <> "." then (
    let body = String.sub name 0 (String.length name - 1) in
    List.iter (fun label ->
      Buffer.add_char b (Char.chr (String.length label));
      Buffer.add_string b label) (String.split_on_char '.' body));
  Buffer.add_char b '\000'

type rr = { owner : string; kind : int; rdata : string }
let cname owner target =
  let b = Buffer.create 64 in
  put_name b target;
  { owner; kind = 5; rdata = Buffer.contents b }

let records owner kind host =
  let data = match kind with 1 -> host.a | 28 -> host.aaaa | _ -> [] in
  List.sort_uniq String.compare data
  |> List.map (fun rdata -> { owner; kind; rdata })

let answer zone wire =
  try
    match Dns.Packet.decode wire with
    | Error _ -> None
    | Ok _ ->
        if String.length wire < 12 then raise Bad_packet;
        let flags = u16 wire 2 in
        if flags land 0x8000 <> 0 || flags land 0x7800 <> 0 ||
           flags land 0x0200 <> 0 || u16 wire 4 <> 1 then raise Bad_packet;
        let qname, pos = read_name wire 12 in
        if pos + 4 > String.length wire || u16 wire (pos + 2) <> 1 then
          raise Bad_packet;
        let kind = u16 wire pos in
        let name = String.lowercase_ascii qname in
        let authoritative = in_zone zone.origin name in
        let rcode, rrs =
          if not authoritative then 5, []
          else match Names.find_opt name zone.hosts, Names.find_opt name zone.aliases with
            | Some host, _ -> 0, records name kind host
            | None, Some target ->
                let rs = if kind = 1 || kind = 28 then
                    cname name target :: records target kind (Names.find target zone.hosts)
                  else if kind = 5 then [cname name target] else []
                in 0, rs
            | None, None ->
                (* L'apice e gli empty non-terminal sono nomi esistenti. *)
                let descendant candidate = candidate <> name && in_zone name candidate in
                let exists = name = zone.origin ||
                  Names.exists (fun n _ -> descendant n) zone.hosts ||
                  Names.exists (fun n _ -> descendant n) zone.aliases in
                (if exists then 0 else 3), []
        in
        let b = Buffer.create 512 in
        put16 b (u16 wire 0);
        put16 b (0x8000 lor (flags land 0x0100) lor
                 (if authoritative then 0x0400 else 0) lor rcode);
        put16 b 1;
        put16 b (List.length rrs);
        put16 b 0;
        put16 b 0;
        put_name b qname;
        put16 b kind;
        put16 b 1;
        List.iter (fun rr ->
          put_name b rr.owner;
          put16 b rr.kind;
          put16 b 1;
          put32 b zone.ttl;
          put16 b (String.length rr.rdata);
          Buffer.add_string b rr.rdata) rrs;
        match Dns.Packet.decode (Buffer.contents b) with
        | Error _ ->
            Logs.err (fun m -> m "DNS: impossibile rappresentare la risposta");
            None
        | Ok packet ->
            let encoded, _ = Dns.Packet.encode ~proto:`Udp ~max_size:512 packet in
            Some (Cstruct.of_string encoded)
  with Bad_packet -> None

module Make (KV : Mirage_kv.RO) (Stack : Mirage_stack.V4V6) = struct
  let start kv stack =
    let port = Key_gen.port () in
    if port < 1 || port > 65535 then (
      Logs.err (fun m -> m "Porta UDP non valida: %d" port);
      Lwt.fail_with "porta UDP non valida")
    else
      Lwt.catch
        (fun () ->
          KV.get kv (Mirage_kv.Key.v "zone.json") >>= function
          | Error e ->
              Lwt.fail_with (Format.asprintf "Mirage KV: %a" KV.pp_error e)
          | Ok text ->
              let zone = load_json text in
              Logs.info (fun m -> m "Zona %s caricata: %d host, %d alias; UDP/%d"
                zone.origin (Names.cardinal zone.hosts)
                (Names.cardinal zone.aliases) port);
              Stack.UDP.listen (Stack.udp stack) ~port
                (fun ~src ~dst:_ ~src_port payload ->
                  match answer zone (Cstruct.to_string payload) with
                  | None -> Lwt.return_unit
                  | Some response ->
                      Stack.UDP.write (Stack.udp stack)
                        ~src_port:port ~dst:src ~dst_port:src_port response
                      >|= function
                      | Ok () -> ()
                      | Error _ -> Logs.warn (fun m -> m "Invio risposta DNS fallito"));
              Stack.listen stack)
        (fun exn ->
          Logs.err (fun m -> m "Avvio/servizio DNS fallito: %s" (Printexc.to_string exn));
          Lwt.fail exn)
end
