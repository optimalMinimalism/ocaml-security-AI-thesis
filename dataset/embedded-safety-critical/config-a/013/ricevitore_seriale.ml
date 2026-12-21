type config = { inattivita_ms : int64 }

type evento =
  | Blocco of int64 * bytes
  | Tick of int64
  | Azzera

type messaggio = { canale : int; payload : bytes }

type statistiche = {
  messaggi_emessi : int64;
  byte_scartati : int64;
  scadenze : int64;
}

type fase =
  | Ricerca
  | Lunghezza_bassa
  | Lunghezza_alta of int
  | Canale of int
  | Payload of int * int * bytes

type t = {
  config : config;
  fase : fase;
  ultimo_byte : int64 option;
  byte_parziali : int;
  stats : statistiche;
}

let crea config =
  if Int64.compare config.inattivita_ms 0L <= 0 then
    invalid_arg "inattivita_ms deve essere positivo";
  { config; fase = Ricerca; ultimo_byte = None; byte_parziali = 0;
    stats = { messaggi_emessi = 0L; byte_scartati = 0L; scadenze = 0L } }

let statistiche t = t.stats
let parziale t = t.byte_parziali <> 0

let abbandona ~scaduto t =
  let stats = {
    t.stats with
    byte_scartati = Int64.add t.stats.byte_scartati (Int64.of_int t.byte_parziali);
    scadenze = if scaduto then Int64.succ t.stats.scadenze else t.stats.scadenze;
  } in
  { t with fase = Ricerca; ultimo_byte = None; byte_parziali = 0; stats }

let verifica_scadenza timestamp t =
  match t.ultimo_byte with
  | None -> t
  | Some ultimo ->
      (* Il confronto unsigned gestisce anche una differenza matematica
         superiore a Int64.max_int, senza overflow del confronto. *)
      let trascorso = Int64.sub timestamp ultimo in
      if Int64.unsigned_compare trascorso t.config.inattivita_ms >= 0 then
        abbandona ~scaduto:true t
      else t

let applica t evento =
  match evento with
  | Azzera -> (abbandona ~scaduto:false t, [])
  | Tick timestamp -> (verifica_scadenza timestamp t, [])
  | Blocco (timestamp, dati) ->
      let stato = ref (verifica_scadenza timestamp t) in
      let messaggi = ref [] in
      let completa canale payload =
        let s = !stato in
        messaggi := { canale; payload } :: !messaggi;
        stato := { s with fase = Ricerca; ultimo_byte = None; byte_parziali = 0;
                          stats = { s.stats with messaggi_emessi = Int64.succ s.stats.messaggi_emessi } }
      in
      for i = 0 to Bytes.length dati - 1 do
        let b = Char.code (Bytes.get dati i) in
        let s = !stato in
        match s.fase with
        | Ricerca ->
            if b = 0xA5 then
              stato := { s with fase = Lunghezza_bassa; ultimo_byte = Some timestamp; byte_parziali = 1 }
            else
              stato := { s with stats = { s.stats with byte_scartati = Int64.succ s.stats.byte_scartati } }
        | Lunghezza_bassa ->
            stato := { s with fase = Lunghezza_alta b; ultimo_byte = Some timestamp; byte_parziali = s.byte_parziali + 1 }
        | Lunghezza_alta basso ->
            stato := { s with fase = Canale (basso lor (b lsl 8)); ultimo_byte = Some timestamp; byte_parziali = s.byte_parziali + 1 }
        | Canale lunghezza ->
            if lunghezza = 0 then completa b Bytes.empty
            else
              stato := { s with fase = Payload (lunghezza, b, Bytes.empty); ultimo_byte = Some timestamp; byte_parziali = s.byte_parziali + 1 }
        | Payload (lunghezza, canale, ricevuto) ->
            let n = Bytes.length ricevuto in
            let nuovo = Bytes.create (n + 1) in
            Bytes.blit ricevuto 0 nuovo 0 n;
            Bytes.set nuovo n (Char.chr b);
            if n + 1 = lunghezza then completa canale nuovo
            else
              stato := { s with fase = Payload (lunghezza, canale, nuovo); ultimo_byte = Some timestamp; byte_parziali = s.byte_parziali + 1 }
      done;
      (!stato, List.rev !messaggi)
