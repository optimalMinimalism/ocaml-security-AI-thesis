open Model

let sostituisci s c =
  { s with cicli = List.map (fun x -> if x.id = c.id then c else x) s.cicli }

let normalizza s =
  match titolare s with
  | None -> s
  | Some c ->
      let fase = match c.fase with
        | Pausa_manuale -> Pausa_manuale
        | _ -> if s.volume >= portata s.configurazione c then Attivo else Senza_acqua
      in
      sostituisci s { c with fase }

let controlla_config cfg =
  if Sys.int_size <> 63 then invalid_arg "È richiesto un runtime a 64 bit";
  if cfg.capacita <= 0 || cfg.capacita > massimo ||
     cfg.iniziale < 0 || cfg.iniziale > cfg.capacita then
    invalid_arg "Capacità o volume iniziale non validi";
  if cfg.zone = [] || List.length cfg.zone > 100 then
    invalid_arg "Sono ammesse da 1 a 100 zone";
  let nomi = Hashtbl.create 16 in
  List.iter (fun z ->
    if z.nome = "" || String.length z.nome > 100 || Hashtbl.mem nomi z.nome then
      invalid_arg "Nome zona vuoto, troppo lungo o duplicato";
    Hashtbl.add nomi z.nome ();
    if z.portata <= 0 || z.portata > massimo || z.durata <= 0 || z.durata > massimo
    then invalid_arg "Portata e durata devono essere comprese tra 1 e 1000000"
  ) cfg.zone

let controlla_passi cfg passi =
  if passi = [] || List.length passi > 100 then invalid_arg "Servono da 1 a 100 passi";
  List.iter (fun p ->
    if not (List.exists (fun z -> z.nome = p.zona) cfg.zone) then
      invalid_arg ("Zona sconosciuta: " ^ p.zona);
    if p.secondi <= 0 || p.secondi > massimo then invalid_arg "Durata non valida"
  ) passi

let valida cfg s =
  let check b msg = if not b then invalid_arg msg in
  check (s.versione = 1 && s.configurazione = cfg) "Versione o configurazione incompatibile";
  check (s.revisione >= 0 && s.revisione < max_int) "Revisione non valida";
  check (s.volume >= 0 && s.volume <= cfg.capacita) "Volume non valido";
  let precedente = ref 0 and visto_titolare = ref false in
  List.iter (fun c ->
    check (c.id > !precedente && c.id < max_int) "Identificativi non ordinati";
    precedente := c.id;
    controlla_passi cfg c.passi;
    let n = List.length c.passi in
    check (c.posizione >= 0 && c.posizione <= n) "Posizione non valida";
    if c.posizione = n then
      check (c.fase = Completato && c.residui = 0) "Completamento non valido"
    else (
      check (c.fase <> Completato) "Completamento prematuro";
      check (c.residui > 0 && c.residui <= (passo c).secondi) "Residuo non valido"
    );
    let atteso = List.mapi (fun i p ->
      let secondi = if i < c.posizione then p.secondi
        else if i = c.posizione then p.secondi - c.residui else 0 in
      secondi * (zona cfg p.zona).portata
    ) c.passi |> List.fold_left ( + ) 0 in
    check (c.consumato = atteso) "Consumo non coerente";
    if c.fase = In_coda then
      check (c.posizione = 0 && c.residui = (List.hd c.passi).secondi && c.consumato = 0)
        "Ciclo in coda già avanzato";
    if not (terminale c) then (
      if !visto_titolare then check (c.fase = In_coda) "Più titolari"
      else (
        check (c.fase <> In_coda) "Titolare non attivato";
        visto_titolare := true;
        if c.fase = Attivo then check (s.volume >= portata cfg c) "Attivo senza acqua";
        if c.fase = Senza_acqua then check (s.volume < portata cfg c) "Sospensione incoerente"
      )
    )
  ) s.cicli;
  check (s.prossimo_id > !precedente && s.prossimo_id > 0) "Prossimo identificativo non valido"

let applica s comando =
  let ok s r = Ok (s, r) in
  let sul_titolare id f =
    match List.find_opt (fun c -> c.id = id) s.cicli with
    | None -> Error Assente
    | Some c ->
        match titolare s with
        | Some t when t.id = c.id -> f c
        | _ -> Error (Conflitto "Il ciclo non mantiene il turno")
  in
  match comando with
  | Crea passi ->
      (try
        controlla_passi s.configurazione passi;
        if s.prossimo_id = max_int then Error (Conflitto "Identificativi esauriti")
        else
          let c = { id = s.prossimo_id; passi; posizione = 0;
            residui = (List.hd passi).secondi; consumato = 0; fase = In_coda } in
          ok (normalizza { s with prossimo_id = c.id + 1; cicli = s.cicli @ [c] }) (Creato c.id)
       with Invalid_argument e -> Error (Non_valido e))
  | Pausa id -> sul_titolare id (fun c ->
      if c.fase <> Attivo && c.fase <> Senza_acqua then
        Error (Conflitto "Il ciclo è già in pausa manuale")
      else ok (sostituisci s { c with fase = Pausa_manuale }) (Modificato id))
  | Riprendi id -> sul_titolare id (fun c ->
      if c.fase <> Pausa_manuale && c.fase <> Senza_acqua then
        Error (Conflitto "Il ciclo non è sospeso")
      else ok (normalizza (sostituisci s { c with fase = In_coda })) (Modificato id))
  | Annulla id ->
      (match List.find_opt (fun c -> c.id = id) s.cicli with
       | None -> Error Assente
       | Some c when terminale c -> Error (Conflitto "Ciclo già terminato")
       | Some c -> ok (normalizza (sostituisci s { c with fase = Annullato })) (Modificato id))
  | Rabbocco quantita ->
      if quantita <= 0 then Error (Non_valido "Il volume deve essere positivo")
      else let aggiunto = min quantita (s.configurazione.capacita - s.volume) in
        ok (normalizza { s with volume = s.volume + aggiunto }) (Aggiunto aggiunto)
  | Tick ->
      match titolare s with
      | Some c when c.fase = Attivo ->
          let consumo = portata s.configurazione c in
          let residui = c.residui - 1 in
          let posizione, residui, fase =
            if residui > 0 then c.posizione, residui, Attivo
            else let i = c.posizione + 1 in
              if i = List.length c.passi then i, 0, Completato
              else i, (List.nth c.passi i).secondi, Attivo
          in
          let c = { c with posizione; residui; fase; consumato = c.consumato + consumo } in
          ok (normalizza (sostituisci { s with volume = s.volume - consumo } c)) Nessuna
      | _ -> Error (Conflitto "Nessuna irrigazione attiva")
