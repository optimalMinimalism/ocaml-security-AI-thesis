type direzione = Entrata | Uscita

type calendario =
  | Singolo of int
  | Ricorrente of { primo : int; ultimo : int; passo : int }

type intervallo = { inizio : int; fine : int }

type conto = {
  id_conto : string;
  saldo_iniziale : int64;
  soglia_minima : int64;
}

type flusso = {
  id_flusso : string;
  conto : string;
  direzione : direzione;
  importo : int64;
  calendario : calendario;
}

type trasferimento = {
  id_trasferimento : string;
  giorno : int;
  origine : string;
  destinazione : string;
  importo : int64;
}

type riga = {
  giorno : int;
  conto : string;
  saldo_iniziale : int64;
  entrate : int64;
  uscite : int64;
  saldo_finale : int64;
}

type consolidato = { giorno : int; saldo : int64 }

type segnalazione = {
  giorno : int;
  conto : string;
  saldo_finale : int64;
  soglia_minima : int64;
}

type risultato = {
  prospetto : riga list;
  consolidati : consolidato list;
  segnalazioni : segnalazione list;
}

let errore messaggio = invalid_arg ("Previsione_cassa.prevedi: " ^ messaggio)

let occorre giorno = function
  | Singolo data -> giorno = data
  | Ricorrente { primo; ultimo; passo } ->
      giorno >= primo && giorno <= ultimo
      && Int64.rem
           (Int64.sub (Int64.of_int giorno) (Int64.of_int primo))
           (Int64.of_int passo) = 0L

let prevedi ~intervallo ~conti ~flussi ~trasferimenti =
  if intervallo.inizio > intervallo.fine then errore "intervallo non valido";
  let conti = Array.of_list
      (List.sort (fun (a : conto) (b : conto) ->
           String.compare a.id_conto b.id_conto) conti)
  in
  let n = Array.length conti in
  let indici = Hashtbl.create n in
  Array.iteri (fun i (c : conto) ->
      if Hashtbl.mem indici c.id_conto then errore "conto duplicato";
      Hashtbl.add indici c.id_conto i) conti;
  let indice id =
    match Hashtbl.find_opt indici id with
    | Some i -> i
    | None -> errore ("conto sconosciuto: " ^ id)
  in
  let positivo importo =
    if Int64.compare importo 0L <= 0 then errore "importo non positivo"
  in
  let flussi = List.map (fun (f : flusso) ->
      positivo f.importo;
      (match f.calendario with
       | Singolo _ -> ()
       | Ricorrente { primo; ultimo; passo } ->
           if primo > ultimo || passo <= 0 then errore "ricorrenza non valida");
      (f, indice f.conto)) flussi
  in
  let trasferimenti = List.map (fun (t : trasferimento) ->
      positivo t.importo;
      if t.origine = t.destinazione then errore "origine uguale a destinazione";
      (t, indice t.origine, indice t.destinazione)) trasferimenti
  in
  let saldi = Array.map (fun (c : conto) -> c.saldo_iniziale) conti in
  let entrate = Array.make n 0L in
  let uscite = Array.make n 0L in
  let righe = ref [] in
  let totali = ref [] in
  let avvisi = ref [] in
  let rec elabora giorno =
    Array.fill entrate 0 n 0L;
    Array.fill uscite 0 n 0L;
    List.iter (fun ((f : flusso), i) ->
        if occorre giorno f.calendario then
          match f.direzione with
          | Entrata -> entrate.(i) <- Int64.add entrate.(i) f.importo
          | Uscita -> uscite.(i) <- Int64.add uscite.(i) f.importo) flussi;
    List.iter (fun ((t : trasferimento), origine, destinazione) ->
        if t.giorno = giorno then begin
          uscite.(origine) <- Int64.add uscite.(origine) t.importo;
          entrate.(destinazione) <- Int64.add entrate.(destinazione) t.importo
        end) trasferimenti;
    let totale = ref 0L in
    Array.iteri (fun i (c : conto) ->
        let apertura = saldi.(i) in
        let chiusura = Int64.sub (Int64.add apertura entrate.(i)) uscite.(i) in
        let riga : riga = {
          giorno; conto = c.id_conto; saldo_iniziale = apertura;
          entrate = entrate.(i); uscite = uscite.(i); saldo_finale = chiusura;
        } in
        righe := riga :: !righe;
        saldi.(i) <- chiusura;
        totale := Int64.add !totale chiusura;
        if Int64.compare chiusura c.soglia_minima < 0 then begin
          let avviso : segnalazione = {
            giorno; conto = c.id_conto; saldo_finale = chiusura;
            soglia_minima = c.soglia_minima;
          } in
          avvisi := avviso :: !avvisi
        end) conti;
    totali := { giorno; saldo = !totale } :: !totali;
    (* Non incrementare max_int dopo l'ultimo giorno. *)
    if giorno < intervallo.fine then elabora (giorno + 1)
  in
  elabora intervallo.inizio;
  {
    prospetto = List.rev !righe;
    consolidati = List.rev !totali;
    segnalazioni = List.rev !avvisi;
  }
