type zone = { nome : string; portata : int; durata : int }
type config = { zone : zone list; capacita : int; iniziale : int }
type fase = Attesa | Attivo | Pausa | Acqua | Completato | Annullato
type passo = { zona : string; durata : int }
type ciclo = {
  id : int;
  passi : passo list;
  indice : int;
  residui : int;
  consumato : int;
  fase : fase;
}
type stato = { volume : int; prossimo_id : int; cicli : ciclo list }
type errore = Non_trovato | Conflitto of string | Invalido of string

let iniziale c = { volume = c.iniziale; prossimo_id = 1; cicli = [] }
let zona c nome = List.find_opt (fun z -> z.nome = nome) c.zone
let terminale = function Completato | Annullato -> true | _ -> false
let corrente s = List.find_opt (fun c -> not (terminale c.fase)) s.cicli
let passo c = List.nth c.passi c.indice
let portata cfg c = (Option.get (zona cfg (passo c).zona)).portata
let cambia s ciclo =
  { s with cicli = List.map (fun c -> if c.id = ciclo.id then ciclo else c) s.cicli }

let stabilizza cfg s =
  match corrente s with
  | Some c when c.fase = Attesa ->
      cambia s { c with fase = if s.volume >= portata cfg c then Attivo else Acqua }
  | Some c when c.fase = Attivo && s.volume < portata cfg c ->
      cambia s { c with fase = Acqua }
  | Some c when c.fase = Acqua && s.volume >= portata cfg c ->
      cambia s { c with fase = Attivo }
  | _ -> s

let crea cfg s passi =
  if passi = [] then Error (Invalido "La lista delle zone è vuota")
  else if List.exists (fun p -> p.durata <= 0 || zona cfg p.zona = None) passi then
    Error (Invalido "Zona sconosciuta o durata non positiva")
  else if s.prossimo_id = max_int then Error (Conflitto "Identificativi esauriti")
  else
    let c = { id = s.prossimo_id; passi; indice = 0;
              residui = (List.hd passi).durata; consumato = 0; fase = Attesa } in
    let s = stabilizza cfg { s with prossimo_id = s.prossimo_id + 1; cicli = s.cicli @ [c] } in
    Ok (s, c.id)

let trova s id = List.find_opt (fun c -> c.id = id) s.cicli
let turno s id = match corrente s with Some c -> c.id = id | None -> false
let modifica cfg s id azione =
  match trova s id with
  | None -> Error Non_trovato
  | Some c ->
      let fase = match azione with
        | `Annulla when not (terminale c.fase) -> Some Annullato
        | `Pausa when turno s id && (c.fase = Attivo || c.fase = Acqua) -> Some Pausa
        | `Riprendi when turno s id && c.fase = Pausa ->
            Some (if s.volume >= portata cfg c then Attivo else Acqua)
        | _ -> None
      in
      match fase with
      | None -> Error (Conflitto "Operazione incompatibile con lo stato corrente")
      | Some fase -> Ok (stabilizza cfg (cambia s { c with fase }))

let rabbocco cfg s quantita =
  if quantita <= 0 then Error (Invalido "Il volume deve essere positivo")
  else let aggiunto = min quantita (cfg.capacita - s.volume) in
    Ok (stabilizza cfg { s with volume = s.volume + aggiunto }, aggiunto)

let tick cfg s =
  match corrente s with
  | Some c when c.fase = Attivo ->
      let q = portata cfg c in
      if s.volume < q then stabilizza cfg s
      else
        let residui = c.residui - 1 in
        let c = { c with residui; consumato = c.consumato + q } in
        let c = if residui > 0 then c else
          let indice = c.indice + 1 in
          if indice = List.length c.passi then { c with fase = Completato; residui = 0 }
          else { c with indice; residui = (List.nth c.passi indice).durata }
        in
        stabilizza cfg (cambia { s with volume = s.volume - q } c)
  | _ -> s
