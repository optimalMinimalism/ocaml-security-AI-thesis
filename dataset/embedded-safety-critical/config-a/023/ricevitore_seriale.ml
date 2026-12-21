type config = {
  inattivita_massima_ms : int64;
}

type evento =
  | Blocco of int64 * bytes
  | Tick of int64
  | Azzera

type messaggio = {
  canale : int;
  payload : bytes;
}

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
      canale : int;
      mancanti : int;
      inverso : char list;
    }

type incompleto = {
  fase : fase;
  ultimo_byte_ms : int64;
  ricevuti : int;
}

type t = {
  limite_ms : int64;
  corrente : incompleto option;
  contatori : statistiche;
}

let crea config =
  if Int64.compare config.inattivita_massima_ms 0L <= 0 then
    invalid_arg "Ricevitore_seriale.crea: limite di inattività non positivo";
  {
    limite_ms = config.inattivita_massima_ms;
    corrente = None;
    contatori = {
      messaggi_emessi = 0L;
      byte_scartati = 0L;
      scadenze = 0L;
    };
  }

let statistiche t = t.contatori

let parziale t =
  match t.corrente with
  | None -> false
  | Some _ -> true

let abbandona t ~scadenza =
  match t.corrente with
  | None -> t
  | Some p ->
      {
        t with
        corrente = None;
        contatori = {
          t.contatori with
          byte_scartati =
            Int64.add t.contatori.byte_scartati (Int64.of_int p.ricevuti);
          scadenze =
            if scadenza then Int64.succ t.contatori.scadenze
            else t.contatori.scadenze;
        };
      }

let verifica_scadenza t adesso =
  match t.corrente with
  | None -> t
  | Some p ->
      (* Con timestamp signed non decrescenti, la differenza matematica
         appartiene a [0, 2^64-1]. Il confronto unsigned gestisce anche
         differenze che eccedono Int64.max_int. *)
      let trascorso = Int64.sub adesso p.ultimo_byte_ms in
      if Int64.unsigned_compare trascorso t.limite_ms >= 0 then
        abbandona t ~scadenza:true
      else t

let emetti t canale payload =
  let messaggio = { canale; payload } in
  let nuovo = {
    t with
    corrente = None;
    contatori = {
      t.contatori with
      messaggi_emessi = Int64.succ t.contatori.messaggi_emessi;
    };
  } in
  nuovo, Some messaggio

let ricevi_byte t timestamp byte =
  let valore = Char.code byte in
  match t.corrente with
  | None ->
      if valore = 0xA5 then
        {
          t with
          corrente = Some {
            fase = Lunghezza_bassa;
            ultimo_byte_ms = timestamp;
            ricevuti = 1;
          };
        }, None
      else
        {
          t with
          contatori = {
            t.contatori with
            byte_scartati = Int64.succ t.contatori.byte_scartati;
          };
        }, None
  | Some precedente ->
      let p = {
        precedente with
        ultimo_byte_ms = timestamp;
        ricevuti = precedente.ricevuti + 1;
      } in
      let continua fase =
        { t with corrente = Some { p with fase } }, None
      in
      match p.fase with
      | Lunghezza_bassa -> continua (Lunghezza_alta valore)
      | Lunghezza_alta basso ->
          continua (Canale (basso lor (valore lsl 8)))
      | Canale lunghezza ->
          if lunghezza = 0 then emetti t valore (Bytes.create 0)
          else
            continua (Payload {
              canale = valore;
              mancanti = lunghezza;
              inverso = [];
            })
      | Payload { canale; mancanti; inverso } ->
          let inverso = byte :: inverso in
          if mancanti = 1 then
            let payload = Bytes.of_seq (List.to_seq (List.rev inverso)) in
            emetti t canale payload
          else
            continua (Payload {
              canale;
              mancanti = mancanti - 1;
              inverso;
            })

let applica t = function
  | Azzera -> abbandona t ~scadenza:false, []
  | Tick timestamp -> verifica_scadenza t timestamp, []
  | Blocco (timestamp, dati) ->
      let t = verifica_scadenza t timestamp in
      let lunghezza = Bytes.length dati in
      let rec elabora indice stato messaggi_inversi =
        if indice = lunghezza then stato, List.rev messaggi_inversi
        else
          let stato, messaggio =
            ricevi_byte stato timestamp (Bytes.get dati indice)
          in
          let messaggi_inversi =
            match messaggio with
            | None -> messaggi_inversi
            | Some m -> m :: messaggi_inversi
          in
          elabora (indice + 1) stato messaggi_inversi
      in
      elabora 0 t []
