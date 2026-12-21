type conto = { id : string; saldo_iniziale : int64; soglia_minima : int64 }
type direzione = Entrata | Uscita
type calendario =
  | Giorno_singolo of int
  | Ricorrente of { primo : int; ultimo : int; passo : int }
type flusso = {
  id_flusso : string; conto : string; direzione : direzione;
  importo : int64; calendario : calendario;
}
type trasferimento = {
  id_trasferimento : string; giorno : int; origine : string;
  destinazione : string; importo : int64;
}
type riga = {
  giorno : int; conto : string; saldo_iniziale : int64;
  entrate : int64; uscite : int64; saldo_finale : int64;
}
type consolidato = { giorno : int; saldo : int64 }
type segnalazione = { giorno : int; conto : string; saldo : int64; soglia : int64 }
type risultato = {
  prospetto : riga list; consolidati : consolidato list;
  segnalazioni : segnalazione list;
}

let prevedi ~inizio ~fine ~conti ~flussi ~trasferimenti =
  if inizio > fine then invalid_arg "intervallo non valido";
  let conti = List.sort (fun (a : conto) (b : conto) -> String.compare a.id b.id) conti in
  let saldi = Hashtbl.create (List.length conti) in
  List.iter (fun (c : conto) ->
    if Hashtbl.mem saldi c.id then invalid_arg "conto duplicato";
    Hashtbl.add saldi c.id c.saldo_iniziale) conti;
  let verifica_conto id =
    if not (Hashtbl.mem saldi id) then invalid_arg "conto inesistente"
  in
  let verifica_importo x =
    if Int64.compare x 0L <= 0 then invalid_arg "importo non positivo"
  in
  List.iter (fun (f : flusso) ->
    verifica_conto f.conto;
    verifica_importo f.importo;
    match f.calendario with
    | Giorno_singolo _ -> ()
    | Ricorrente { primo; ultimo; passo } ->
        if primo > ultimo || passo <= 0 then invalid_arg "calendario non valido") flussi;
  List.iter (fun (t : trasferimento) ->
    verifica_conto t.origine;
    verifica_conto t.destinazione;
    verifica_importo t.importo;
    if t.origine = t.destinazione then invalid_arg "trasferimento sullo stesso conto") trasferimenti;
  let avviene giorno = function
    | Giorno_singolo g -> giorno = g
    | Ricorrente { primo; ultimo; passo } ->
        giorno >= primo && giorno <= ultimo &&
        Int64.rem (Int64.sub (Int64.of_int giorno) (Int64.of_int primo))
          (Int64.of_int passo) = 0L
  in
  let righe = ref [] and consolidati = ref [] and segnalazioni = ref [] in
  let giorno = ref inizio and finito = ref false in
  while not !finito do
    let movimenti = Hashtbl.create (List.length conti) in
    let aggiungi id entrata importo =
      let entrate, uscite = match Hashtbl.find_opt movimenti id with
        | Some m -> m | None -> (0L, 0L)
      in
      Hashtbl.replace movimenti id
        (if entrata then (Int64.add entrate importo, uscite)
         else (entrate, Int64.add uscite importo))
    in
    List.iter (fun (f : flusso) ->
      if avviene !giorno f.calendario then
        aggiungi f.conto (f.direzione = Entrata) f.importo) flussi;
    List.iter (fun (t : trasferimento) ->
      if t.giorno = !giorno then begin
        aggiungi t.origine false t.importo;
        aggiungi t.destinazione true t.importo
      end) trasferimenti;
    let totale = ref 0L in
    List.iter (fun (c : conto) ->
      let iniziale = Hashtbl.find saldi c.id in
      let entrate, uscite = match Hashtbl.find_opt movimenti c.id with
        | Some m -> m | None -> (0L, 0L)
      in
      let finale = Int64.sub (Int64.add iniziale entrate) uscite in
      Hashtbl.replace saldi c.id finale;
      totale := Int64.add !totale finale;
      righe := { giorno = !giorno; conto = c.id; saldo_iniziale = iniziale;
                 entrate; uscite; saldo_finale = finale } :: !righe;
      if Int64.compare finale c.soglia_minima < 0 then
        segnalazioni := { giorno = !giorno; conto = c.id; saldo = finale;
                          soglia = c.soglia_minima } :: !segnalazioni) conti;
    consolidati := { giorno = !giorno; saldo = !totale } :: !consolidati;
    if !giorno = fine then finito := true else giorno := !giorno + 1
  done;
  { prospetto = List.rev !righe; consolidati = List.rev !consolidati;
    segnalazioni = List.rev !segnalazioni }
