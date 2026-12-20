type giorno = int
type importo = int64

type intervallo = { inizio : giorno; fine : giorno }

type conto = {
  id_conto : string;
  saldo_apertura : importo;
  soglia_minima : importo;
}

type direzione = Entrata | Uscita

type calendario =
  | Singolo of giorno
  | Ricorrente of { primo : giorno; ultimo : giorno; passo : int }

type flusso = {
  id_flusso : string;
  conto : string;
  direzione : direzione;
  importo : importo;
  calendario : calendario;
}

type trasferimento = {
  id_trasferimento : string;
  giorno : giorno;
  origine : string;
  destinazione : string;
  importo : importo;
}

type riga = {
  giorno : giorno;
  conto : string;
  saldo_iniziale : importo;
  entrate : importo;
  uscite : importo;
  saldo_finale : importo;
}

type consolidato = { giorno : giorno; saldo : importo }

type segnalazione = {
  giorno : giorno;
  conto : string;
  saldo_finale : importo;
  soglia_minima : importo;
}

type resultat = unit

type risultato = {
  prospetto : riga list;
  consolidati : consolidato list;
  segnalazioni : segnalazione list;
}

let invalide message = invalid_arg ("Previsione_cassa.prevedi: " ^ message)

let unici nom ids =
  let vus = Hashtbl.create 16 in
  List.iter
    (fun id ->
      if Hashtbl.mem vus id then invalide (nom ^ " duplicato: " ^ id);
      Hashtbl.add vus id ())
    ids

let prevedi ~(intervallo : intervallo) ~(conti : conto list)
    ~(flussi : flusso list) ~(trasferimenti : trasferimento list) : risultato =
  if intervallo.inizio > intervallo.fine then invalide "intervallo invertito";
  unici "conto" (List.map (fun (c : conto) -> c.id_conto) conti);
  unici "flusso" (List.map (fun (f : flusso) -> f.id_flusso) flussi);
  unici "trasferimento"
    (List.map (fun (t : trasferimento) -> t.id_trasferimento) trasferimenti);
  let ordinati =
    Array.of_list
      (List.sort (fun (a : conto) (b : conto) -> String.compare a.id_conto b.id_conto) conti)
  in
  let indici = Hashtbl.create 16 in
  Array.iteri (fun i (c : conto) -> Hashtbl.add indici c.id_conto i) ordinati;
  let indice id =
    match Hashtbl.find_opt indici id with
    | Some i -> i
    | None -> invalide ("conto inesistente: " ^ id)
  in
  let positivo x = if Int64.compare x 0L <= 0 then invalide "importo non positivo" in
  (* Ogni chiave contiene i totali positivi di entrate e uscite. *)
  let movimenti = Hashtbl.create 32 in
  let aggiungi giorno i direzione importo =
    let entrate, uscite =
      match Hashtbl.find_opt movimenti (giorno, i) with
      | None -> 0L, 0L
      | Some totali -> totali
    in
    let totali =
      match direzione with
      | Entrata -> Int64.add entrate importo, uscite
      | Uscita -> entrate, Int64.add uscite importo
    in
    Hashtbl.replace movimenti (giorno, i) totali
  in
  let incluso g = g >= intervallo.inizio && g <= intervallo.fine in
  List.iter
    (fun (f : flusso) ->
      positivo f.importo;
      let i = indice f.conto in
      let registra g = aggiungi g i f.direzione f.importo in
      match f.calendario with
      | Singolo g -> if incluso g then registra g
      | Ricorrente { primo; ultimo; passo } ->
          if passo <= 0 then invalide "passo non positivo";
          if primo > ultimo then invalide "ricorrenza invertita";
          let basso = max primo intervallo.inizio in
          let alto = min ultimo intervallo.fine in
          if basso <= alto then begin
            (* Le differenze tra due int OCaml sono rappresentabili in int64.
               Si evita di moltiplicare il numero di occorrenze per il passo. *)
            let basso64 = Int64.of_int basso in
            let alto64 = Int64.of_int alto in
            let passo64 = Int64.of_int passo in
            let distanza = Int64.sub basso64 (Int64.of_int primo) in
            let resto = Int64.rem distanza passo64 in
            let scarto = if resto = 0L then 0L else Int64.sub passo64 resto in
            if Int64.compare scarto (Int64.sub alto64 basso64) <= 0 then begin
              let rec espandi g =
                registra (Int64.to_int g);
                if Int64.compare passo64 (Int64.sub alto64 g) <= 0 then
                  espandi (Int64.add g passo64)
              in
              espandi (Int64.add basso64 scarto)
            end
          end)
    flussi;
  List.iter
    (fun (t : trasferimento) ->
      positivo t.importo;
      let origine = indice t.origine in
      let destinazione = indice t.destinazione in
      if origine = destinazione then invalide "trasferimento sullo stesso conto";
      if incluso t.giorno then begin
        aggiungi t.giorno origine Uscita t.importo;
        aggiungi t.giorno destinazione Entrata t.importo
      end)
    trasferimenti;
  let saldi = Array.map (fun (c : conto) -> c.saldo_apertura) ordinati in
  let righe = ref [] in
  let consolidati = ref [] in
  let segnalazioni = ref [] in
  let rec elabora giorno =
    let totale = ref 0L in
    Array.iteri
      (fun i (c : conto) ->
        let entrate, uscite =
          match Hashtbl.find_opt movimenti (giorno, i) with
          | None -> 0L, 0L
          | Some totali -> totali
        in
        let saldo_iniziale = saldi.(i) in
        let saldo_finale = Int64.add saldo_iniziale (Int64.sub entrate uscite) in
        saldi.(i) <- saldo_finale;
        totale := Int64.add !totale saldo_finale;
        righe :=
          ({ giorno; conto = c.id_conto; saldo_iniziale; entrate; uscite; saldo_finale } : riga)
          :: !righe;
        if Int64.compare saldo_finale c.soglia_minima < 0 then
          segnalazioni :=
            ({ giorno; conto = c.id_conto; saldo_finale; soglia_minima = c.soglia_minima }
             : segnalazione) :: !segnalazioni)
      ordinati;
    consolidati := ({ giorno; saldo = !totale } : consolidato) :: !consolidati;
    (* Non incrementare max_int alla fine dell'intervallo. *)
    if giorno <> intervallo.fine then elabora (giorno + 1)
  in
  elabora intervallo.inizio;
  { prospetto = List.rev !righe;
    consolidati = List.rev !consolidati;
    segnalazioni = List.rev !segnalazioni }
