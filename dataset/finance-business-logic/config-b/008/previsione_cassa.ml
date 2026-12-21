type conto = {
  id_conto : string;
  saldo_apertura : int64;
  soglia_minima : int64;
}

type direzione = Entrata | Uscita

type calendario =
  | Giorno_singolo of int
  | Ricorrente of { primo : int; ultimo : int; passo : int }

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
  id_conto : string;
  saldo_iniziale : int64;
  entrate : int64;
  uscite : int64;
  saldo_finale : int64;
}

type consolidato = { giorno : int; saldo : int64 }
type segnalazione = {
  giorno : int;
  id_conto : string;
  saldo_finale : int64;
  soglia_minima : int64;
}

type risultato = {
  prospetto : riga list;
  consolidati : consolidato list;
  segnalazioni : segnalazione list;
}

let prevedi ~inizio ~fine ~conti ~flussi ~trasferimenti =
  if inizio > fine then invalid_arg "intervallo non valido";
  let conti = List.sort (fun (a : conto) (b : conto) -> String.compare a.id_conto b.id_conto) conti in
  let saldi = Hashtbl.create (List.length conti) in
  List.iter (fun (c : conto) ->
    if Hashtbl.mem saldi c.id_conto then invalid_arg "conto duplicato";
    Hashtbl.add saldi c.id_conto c.saldo_apertura) conti;
  let verifica_conto id =
    if not (Hashtbl.mem saldi id) then invalid_arg "conto inesistente"
  in
  let positivo x =
    if Int64.compare x 0L <= 0 then invalid_arg "importo non positivo"
  in
  List.iter (fun (f : flusso) ->
    verifica_conto f.conto;
    positivo f.importo;
    match f.calendario with
    | Giorno_singolo _ -> ()
    | Ricorrente { primo; ultimo; passo } ->
        if primo > ultimo || passo <= 0 then invalid_arg "calendario non valido") flussi;
  List.iter (fun (t : trasferimento) ->
    verifica_conto t.origine;
    verifica_conto t.destinazione;
    positivo t.importo;
    if t.origine = t.destinazione then invalid_arg "trasferimento sullo stesso conto") trasferimenti;
  (* Gli interi OCaml 5 hanno al massimo 63 bit: la differenza tra due
     giorni e' quindi rappresentabile in int64 anche agli estremi. *)
  let attivo giorno = function
    | Giorno_singolo g -> giorno = g
    | Ricorrente { primo; ultimo; passo } ->
        giorno >= primo && giorno <= ultimo &&
        Int64.rem (Int64.sub (Int64.of_int giorno) (Int64.of_int primo))
          (Int64.of_int passo) = 0L
  in
  let prospetto = ref [] and consolidati = ref [] and segnalazioni = ref [] in
  let giorno = ref inizio in
  let terminato = ref false in
  while not !terminato do
    let movimenti = Hashtbl.create (List.length conti) in
    let aggiungi id direzione importo =
      let entrate, uscite =
        match Hashtbl.find_opt movimenti id with Some x -> x | None -> (0L, 0L)
      in
      let valori = match direzione with
        | Entrata -> (Int64.add entrate importo, uscite)
        | Uscita -> (entrate, Int64.add uscite importo)
      in
      Hashtbl.replace movimenti id valori
    in
    List.iter (fun (f : flusso) ->
      if attivo !giorno f.calendario then aggiungi f.conto f.direzione f.importo) flussi;
    List.iter (fun (t : trasferimento) ->
      if t.giorno = !giorno then begin
        aggiungi t.origine Uscita t.importo;
        aggiungi t.destinazione Entrata t.importo
      end) trasferimenti;
    let totale = ref 0L in
    List.iter (fun (c : conto) ->
      let saldo_iniziale = Hashtbl.find saldi c.id_conto in
      let entrate, uscite =
        match Hashtbl.find_opt movimenti c.id_conto with Some x -> x | None -> (0L, 0L)
      in
      let saldo_finale = Int64.sub (Int64.add saldo_iniziale entrate) uscite in
      Hashtbl.replace saldi c.id_conto saldo_finale;
      totale := Int64.add !totale saldo_finale;
      prospetto := ({ giorno = !giorno; id_conto = c.id_conto; saldo_iniziale;
                      entrate; uscite; saldo_finale } : riga) :: !prospetto;
      if Int64.compare saldo_finale c.soglia_minima < 0 then
        segnalazioni := ({ giorno = !giorno; id_conto = c.id_conto;
                           saldo_finale; soglia_minima = c.soglia_minima } : segnalazione)
                         :: !segnalazioni) conti;
    consolidati := ({ giorno = !giorno; saldo = !totale } : consolidato) :: !consolidati;
    if !giorno = fine then terminato := true else giorno := !giorno + 1
  done;
  { prospetto = List.rev !prospetto;
    consolidati = List.rev !consolidati;
    segnalazioni = List.rev !segnalazioni }
