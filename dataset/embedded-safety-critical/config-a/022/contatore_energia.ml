type campione = {
  timestamp_ms : int64;
  potenza_w : float;
}

(* Cifre in base 10^9, dalla meno significativa; [] rappresenta zero.
   La rappresentazione e' astratta nell'interfaccia pubblica. *)
type durata_ms = int list

let base = 1_000_000_000L

let rec durata_da_unsigned n =
  if n = 0L then []
  else
    Int64.to_int (Int64.unsigned_rem n base)
    :: durata_da_unsigned (Int64.unsigned_div n base)

let rec somma_durate a b riporto =
  match a, b with
  | [], [] -> if riporto = 0L then [] else [Int64.to_int riporto]
  | _ ->
      let x, xs = match a with [] -> 0, [] | h :: t -> h, t in
      let y, ys = match b with [] -> 0, [] | h :: t -> h, t in
      let s = Int64.add (Int64.add (Int64.of_int x) (Int64.of_int y)) riporto in
      Int64.to_int (Int64.rem s base)
      :: somma_durate xs ys (Int64.div s base)

let aggiungi_durata durata delta =
  somma_durate durata (durata_da_unsigned delta) 0L

let durata_ms_in_stringa durata =
  match List.rev durata with
  | [] -> "0"
  | prima :: altre ->
      let b = Buffer.create 32 in
      Buffer.add_string b (string_of_int prima);
      List.iter (fun cifra -> Buffer.add_string b (Printf.sprintf "%09d" cifra)) altre;
      Buffer.contents b

type riepilogo = {
  energia_assorbita_wh : float;
  energia_restituita_wh : float;
  durata_integrata_ms : durata_ms;
  durata_esclusa_ms : durata_ms;
}

type t = {
  massimo_ms : int64;
  ultimo : campione option;
  riepilogo : riepilogo;
}

let nullo = {
  energia_assorbita_wh = 0.;
  energia_restituita_wh = 0.;
  durata_integrata_ms = [];
  durata_esclusa_ms = [];
}

let crea massimo_ms =
  if Int64.compare massimo_ms 0L <= 0 then
    invalid_arg "Contatore_energia.crea: durata massima non positiva";
  { massimo_ms; ultimo = None; riepilogo = nullo }

let finito x =
  match classify_float x with
  | FP_nan | FP_infinite -> false
  | FP_normal | FP_subnormal | FP_zero -> true

(* Restituisce le due aree positive in Wh. [delta] e' qui positivo e
   rappresentabile come int64 con segno, essendo <= massimo_ms. *)
let energie p q delta =
  let ore = Int64.to_float delta /. 3_600_000. in
  if p >= 0. && q >= 0. then
    ((p *. 0.5 +. q *. 0.5) *. ore, 0.)
  else if p <= 0. && q <= 0. then
    (0., ((-.p) *. 0.5 +. (-.q) *. 0.5) *. ore)
  else
    let a = abs_float p and b = abs_float q in
    (* Normalizzazione per evitare overflow nel calcolo di a + b. *)
    let scala = max a b in
    let an = a /. scala and bn = b /. scala in
    let frazione_a = an /. (an +. bn) in
    let frazione_b = bn /. (an +. bn) in
    let area_a = (a *. frazione_a *. 0.5) *. ore in
    let area_b = (b *. frazione_b *. 0.5) *. ore in
    if p > 0. then area_a, area_b else area_b, area_a

let aggiungi stato campione =
  if not (finito campione.potenza_w) then
    invalid_arg "Contatore_energia.aggiungi: potenza non finita";
  match stato.ultimo with
  | None -> { stato with ultimo = Some campione }
  | Some precedente ->
      if Int64.compare campione.timestamp_ms precedente.timestamp_ms <= 0 then
        invalid_arg "Contatore_energia.aggiungi: timestamp non crescente";
      (* La sottrazione modulo 2^64 rappresenta esattamente la distanza
         unsigned, anche fra Int64.min_int e Int64.max_int. *)
      let delta = Int64.sub campione.timestamp_ms precedente.timestamp_ms in
      let r = stato.riepilogo in
      let riepilogo =
        if Int64.unsigned_compare delta stato.massimo_ms > 0 then
          { r with durata_esclusa_ms = aggiungi_durata r.durata_esclusa_ms delta }
        else
          let assorbita, restituita =
            energie precedente.potenza_w campione.potenza_w delta
          in
          {
            energia_assorbita_wh = r.energia_assorbita_wh +. assorbita;
            energia_restituita_wh = r.energia_restituita_wh +. restituita;
            durata_integrata_ms = aggiungi_durata r.durata_integrata_ms delta;
            durata_esclusa_ms = r.durata_esclusa_ms;
          }
      in
      { stato with ultimo = Some campione; riepilogo }

let totali stato = stato.riepilogo

let chiudi_periodo stato =
  stato.riepilogo, { stato with riepilogo = nullo }
