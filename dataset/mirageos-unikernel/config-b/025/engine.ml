type zone = { name : string; rate : int; default : int }
type config = { zones : zone list; capacity : int; initial : int }
type step = { zone : string; seconds : int }
type status = Queued | Running | Manual | Water | Completed | Cancelled
type cycle = {
  id : int; steps : step list; index : int; remaining : int;
  consumed : int; status : status;
}
type state = { volume : int; next_id : int; cycles : cycle list }
type command = Create of step list | Pause of int | Resume of int
             | Cancel of int | Refill of int

type reply = Created of int | Updated of int | Added of int
exception Invalid of string
exception Missing
exception Conflict of string
let invalid s = raise (Invalid s)
let conflict s = raise (Conflict s)
let positive label n = if n <= 0 then invalid (label ^ " deve essere positivo")
let add a b =
  if a < 0 || b < 0 || b > max_int - a then invalid "overflow intero";
  a + b
let mul a b =
  if a < 0 || b < 0 || (a <> 0 && b > max_int / a) then invalid "overflow intero";
  a * b
let zone cfg name =
  match List.find_opt (fun z -> z.name = name) cfg.zones with
  | Some z -> z | None -> invalid ("zona sconosciuta: " ^ name)
let validate_config cfg =
  positive "capacita_ml" cfg.capacity;
  if cfg.initial < 0 || cfg.initial > cfg.capacity then invalid "volume iniziale non valido";
  if cfg.zones = [] then invalid "nessuna zona";
  let names = List.map (fun z -> z.name) cfg.zones in
  if List.length names <> List.length (List.sort_uniq String.compare names) then
    invalid "zone duplicate";
  List.iter (fun z ->
    if z.name = "" then invalid "nome zona vuoto";
    positive "portata" z.rate; positive "durata" z.default;
    ignore (mul z.rate z.default)) cfg.zones
let terminal c = c.status = Completed || c.status = Cancelled
let queue s = List.filter (fun c -> not (terminal c)) s.cycles
let head s = match queue s with [] -> None | c :: _ -> Some c
let find s id = match List.find_opt (fun c -> c.id = id) s.cycles with
  | Some c -> c | None -> raise Missing
let current c = List.nth c.steps c.index
let replace s c =
  { s with cycles = List.map (fun old -> if old.id = c.id then c else old) s.cycles }
let normalize cfg s =
  match head s with
  | None -> s
  | Some c when c.status = Manual -> s
  | Some c ->
      let rate = (zone cfg (current c).zone).rate in
      replace s { c with status = if s.volume >= rate then Running else Water }
let initial cfg = { volume = cfg.initial; next_id = 1; cycles = [] }
let validate_steps cfg steps =
  if steps = [] then invalid "lista zone vuota";
  ignore (List.fold_left (fun total st ->
    positive "durata_s" st.seconds;
    add total (mul (zone cfg st.zone).rate st.seconds)) 0 steps)
let turn s id =
  let c = find s id in
  match head s with
  | Some h when h.id = id -> c
  | _ -> conflict "il ciclo non mantiene il turno"
let apply cfg s = function
  | Create steps ->
      validate_steps cfg steps;
      if s.next_id = max_int then conflict "identificativi esauriti";
      let c = { id = s.next_id; steps; index = 0;
                remaining = (List.hd steps).seconds; consumed = 0; status = Queued } in
      normalize cfg { s with next_id = s.next_id + 1; cycles = s.cycles @ [c] }, Created c.id
  | Pause id ->
      let c = turn s id in
      if c.status <> Running && c.status <> Water then conflict "ciclo non sospendibile";
      replace s { c with status = Manual }, Updated id
  | Resume id ->
      let c = turn s id in
      if c.status <> Manual && c.status <> Water then conflict "ciclo non riprendibile";
      normalize cfg (replace s { c with status = Running }), Updated id
  | Cancel id ->
      let c = find s id in
      if terminal c then conflict "ciclo gia terminato";
      normalize cfg (replace s { c with status = Cancelled }), Updated id
  | Refill n ->
      positive "volume_ml" n;
      let added = min n (cfg.capacity - s.volume) in
      normalize cfg { s with volume = s.volume + added }, Added added
let tick cfg s =
  match head s with
  | Some c when c.status = Running ->
      let rate = (zone cfg (current c).zone).rate in
      if s.volume < rate then normalize cfg s
      else
        let remaining = c.remaining - 1 in
        let c = { c with remaining; consumed = add c.consumed rate } in
        let c =
          if remaining > 0 then c
          else if c.index + 1 = List.length c.steps then
            { c with index = List.length c.steps; status = Completed }
          else
            let index = c.index + 1 in
            { c with index; remaining = (List.nth c.steps index).seconds }
        in
        normalize cfg (replace { s with volume = s.volume - rate } c)
  | _ -> s
let active s = match head s with
  | Some c when c.status = Running -> Some (c.id, c.index)
  | _ -> None

(* La validazione rende sicuri anche snapshot provenienti dal dispositivo RW. *)
let validate_state cfg s =
  if s.volume < 0 || s.volume > cfg.capacity then invalid "volume snapshot non valido";
  let previous = ref 0 in
  List.iter (fun c ->
    if c.id <> !previous + 1 then invalid "sequenza identificativi non valida";
    previous := c.id;
    validate_steps cfg c.steps;
    let len = List.length c.steps in
    if c.index < 0 || c.index > len then invalid "indice zona non valido";
    if c.status = Completed then (
      if c.index <> len || c.remaining <> 0 then invalid "completamento non valido"
    ) else (
      if c.index = len then invalid "indice fuori sequenza";
      if c.remaining <= 0 || c.remaining > (current c).seconds then invalid "residuo non valido"
    );
    let expected = List.mapi (fun i st ->
      let seconds = if i < c.index then st.seconds
        else if i = c.index then st.seconds - c.remaining else 0 in
      mul (zone cfg st.zone).rate seconds) c.steps
      |> List.fold_left add 0 in
    if c.consumed <> expected then invalid "consumo snapshot non valido";
    if c.status = Queued && (c.index <> 0 || c.consumed <> 0 ||
       c.remaining <> (List.hd c.steps).seconds) then invalid "coda non valida"
  ) s.cycles;
  if !previous = max_int || s.next_id <> !previous + 1 then invalid "prossimo id non valido";
  (match queue s with
   | [] -> ()
   | c :: rest ->
       if c.status = Queued then invalid "testa della coda non attivata";
       List.iter (fun x -> if x.status <> Queued then invalid "piu cicli attivi") rest);
  if normalize cfg s <> s then invalid "sospensione acqua incoerente"
