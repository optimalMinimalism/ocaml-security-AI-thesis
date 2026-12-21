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

(* Il payload in costruzione è una lista persistente in ordine inverso. *)
type fase =
  | Ricerca
  | Lunghezza_bassa
  | Lunghezza_alta of int
  | Canale of int
  | Payload of int * int * int * char list

type t = {
  config : config;
  fase : fase;
  byte_parziali : int;
  ultimo_byte : int64 option;
  stats : statistiche;
}

let crea config =
  if Int64.compare config.inattivita_ms 0L <= 0 then
    invalid_arg "Ricevitore_seriale.crea: inattivita_ms deve essere positivo";
  { config; fase = Ricerca; byte_parziali = 0; ultimo_byte = None;
    stats = { messaggi_emessi = 0L; byte_scartati = 0L; scadenze = 0L } }

let statistiche t = t.stats
let parziale t = t.byte_parziali <> 0

let abbandona ~scaduto t =
  if not (parziale t) then t
  else
    let stats = {
      t.stats with
      byte_scartati = Int64.add t.stats.byte_scartati (Int64.of_int t.byte_parziali);
      scadenze = if scaduto then Int64.succ t.stats.scadenze else t.stats.scadenze;
    } in
    { t with fase = Ricerca; byte_parziali = 0; ultimo_byte = None; stats }

(* La differenza fra due timestamp ordinati può eccedere Int64.max_int.
   Il confronto unsigned interpreta correttamente la sottrazione modulo 2^64. *)
let verifica_scadenza timestamp t =
  match t.ultimo_byte with
  | None -> t
  | Some ultimo ->
      let trascorso = Int64.sub timestamp ultimo in
      if Int64.unsigned_compare trascorso t.config.inattivita_ms >= 0 then
        abbandona ~scaduto:true t
      else t

let completa t canale payload =
  let stats = { t.stats with messaggi_emessi = Int64.succ t.stats.messaggi_emessi } in
  ({ t with fase = Ricerca; byte_parziali = 0; ultimo_byte = None; stats },
   { canale; payload })

let applica t evento =
  match evento with
  | Azzera -> (abbandona ~scaduto:false t, [])
  | Tick timestamp -> (verifica_scadenza timestamp t, [])
  | Blocco (timestamp, dati) ->
      let iniziale = verifica_scadenza timestamp t in
      let stato = ref iniziale in
      let messaggi = ref [] in
      for i = 0 to Bytes.length dati - 1 do
        let carattere = Bytes.get dati i in
        let byte = Char.code carattere in
        let t = !stato in
        match t.fase with
        | Ricerca ->
            if byte = 0xA5 then
              stato := { t with fase = Lunghezza_bassa; byte_parziali = 1;
                                ultimo_byte = Some timestamp }
            else
              stato := { t with stats = { t.stats with
                byte_scartati = Int64.succ t.stats.byte_scartati } }
        | Lunghezza_bassa ->
            stato := { t with fase = Lunghezza_alta byte;
                              byte_parziali = t.byte_parziali + 1;
                              ultimo_byte = Some timestamp }
        | Lunghezza_alta basso ->
            stato := { t with fase = Canale (basso lor (byte lsl 8));
                              byte_parziali = t.byte_parziali + 1;
                              ultimo_byte = Some timestamp }
        | Canale lunghezza ->
            if lunghezza = 0 then begin
              let nuovo, messaggio = completa t byte (Bytes.create 0) in
              stato := nuovo;
              messaggi := messaggio :: !messaggi
            end else
              stato := { t with fase = Payload (lunghezza, byte, 0, []);
                                byte_parziali = t.byte_parziali + 1;
                                ultimo_byte = Some timestamp }
        | Payload (lunghezza, canale, ricevuti, inverso) ->
            let ricevuti = ricevuti + 1 in
            let inverso = carattere :: inverso in
            if ricevuti = lunghezza then begin
              let payload = Bytes.create lunghezza in
              let posizione = ref (lunghezza - 1) in
              List.iter (fun c -> Bytes.set payload !posizione c; decr posizione) inverso;
              let nuovo, messaggio = completa t canale payload in
              stato := nuovo;
              messaggi := messaggio :: !messaggi
            end else
              stato := { t with fase = Payload (lunghezza, canale, ricevuti, inverso);
                                byte_parziali = t.byte_parziali + 1;
                                ultimo_byte = Some timestamp }
      done;
      (!stato, List.rev !messaggi)
