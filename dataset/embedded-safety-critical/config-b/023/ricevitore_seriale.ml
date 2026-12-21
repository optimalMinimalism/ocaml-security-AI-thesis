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
  | Lunghezza_bassa
  | Lunghezza_alta of int
  | Canale of int
  | Payload of {
      lunghezza : int;
      canale : int;
      ricevuti : int;
      inverso : char list;
    }

type incompleto = {
  fase : fase;
  byte_ricevuti : int;
  ultimo_byte : int64;
}

type t = {
  config : config;
  corrente : incompleto option;
  contatori : statistiche;
}

let crea config =
  if Int64.compare config.inattivita_ms 0L <= 0 then
    invalid_arg "Ricevitore_seriale.crea: inattivita_ms deve essere positivo";
  {
    config;
    corrente = None;
    contatori = {
      messaggi_emessi = 0L;
      byte_scartati = 0L;
      scadenze = 0L;
    };
  }

let statistiche t = t.contatori
let parziale t = Option.is_some t.corrente

let abbandona ~scadenza t =
  match t.corrente with
  | None -> t
  | Some p ->
      {
        t with
        corrente = None;
        contatori = {
          t.contatori with
          byte_scartati = Int64.add t.contatori.byte_scartati
              (Int64.of_int p.byte_ricevuti);
          scadenze =
            if scadenza then Int64.succ t.contatori.scadenze
            else t.contatori.scadenze;
        };
      }

let valuta_scadenza t ora =
  match t.corrente with
  | None -> t
  | Some p ->
      (* Il confronto unsigned evita overflow anche se la distanza fra
         timestamp int64 ordinati supera Int64.max_int. *)
      let trascorso = Int64.sub ora p.ultimo_byte in
      if Int64.unsigned_compare trascorso t.config.inattivita_ms >= 0 then
        abbandona ~scadenza:true t
      else t

let emetti t messaggio =
  ({
     t with
     corrente = None;
     contatori = {
       t.contatori with
       messaggi_emessi = Int64.succ t.contatori.messaggi_emessi;
     };
   }, Some messaggio)

let tratta_byte t ora byte =
  let valore = Char.code byte in
  match t.corrente with
  | None ->
      if valore = 0xA5 then
        ({ t with corrente = Some {
             fase = Lunghezza_bassa;
             byte_ricevuti = 1;
             ultimo_byte = ora;
           } }, None)
      else
        ({ t with contatori = {
             t.contatori with
             byte_scartati = Int64.succ t.contatori.byte_scartati;
           } }, None)
  | Some p ->
      let continua fase =
        ({ t with corrente = Some {
             fase;
             byte_ricevuti = p.byte_ricevuti + 1;
             ultimo_byte = ora;
           } }, None)
      in
      match p.fase with
      | Lunghezza_bassa -> continua (Lunghezza_alta valore)
      | Lunghezza_alta basso ->
          continua (Canale (basso lor (valore lsl 8)))
      | Canale lunghezza ->
          if lunghezza = 0 then
            emetti t { canale = valore; payload = Bytes.empty }
          else
            continua (Payload {
              lunghezza;
              canale = valore;
              ricevuti = 0;
              inverso = [];
            })
      | Payload dati ->
          let ricevuti = dati.ricevuti + 1 in
          let inverso = byte :: dati.inverso in
          if ricevuti = dati.lunghezza then begin
            let payload = Bytes.create dati.lunghezza in
            let indice = ref (dati.lunghezza - 1) in
            List.iter (fun c ->
              Bytes.set payload !indice c;
              decr indice
            ) inverso;
            emetti t { canale = dati.canale; payload }
          end else
            continua (Payload { dati with ricevuti; inverso })

let applica t = function
  | Azzera -> abbandona ~scadenza:false t, []
  | Tick ora -> valuta_scadenza t ora, []
  | Blocco (ora, dati) ->
      let stato = ref (valuta_scadenza t ora) in
      let messaggi = ref [] in
      for indice = 0 to Bytes.length dati - 1 do
        let successivo, completato =
          tratta_byte !stato ora (Bytes.get dati indice)
        in
        stato := successivo;
        match completato with
        | None -> ()
        | Some m -> messaggi := m :: !messaggi
      done;
      !stato, List.rev !messaggi
