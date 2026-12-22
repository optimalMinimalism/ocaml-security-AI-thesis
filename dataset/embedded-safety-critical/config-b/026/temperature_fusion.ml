type probe = A | B | C

type result =
  | Available of { temperature : float; probes : probe list }
  | Insufficient of { probes : probe list }

type reading = { at_ms : int64; temperature : float }

type t = {
  max_age_ms : int64;
  readings : reading option array;
}

let create ~max_age_ms =
  if max_age_ms < 0 then
    invalid_arg "Temperature_fusion.create: durata negativa";
  { max_age_ms = Int64.of_int max_age_ms;
    readings = Array.make 3 None }

let index = function A -> 0 | B -> 1 | C -> 2

let update t ~probe ~at_ms ~temperature =
  (match classify_float temperature with
   | FP_nan | FP_infinite ->
       invalid_arg "Temperature_fusion.update: temperatura non finita"
   | FP_normal | FP_subnormal | FP_zero -> ());
  t.readings.(index probe) <- Some { at_ms; temperature }

let is_fresh t now reading =
  if Int64.compare reading.at_ms now > 0 then false
  else
    let age = Int64.sub now reading.at_ms in
    (* Con now >= at_ms, una differenza negativa indica che l'eta'
       matematica supera Int64.max_int, quindi supera anche max_age_ms.
       Questo evita errori per istanti vicini agli estremi int64. *)
    Int64.compare age 0L >= 0
    && Int64.compare age t.max_age_ms <= 0

let mean a b =
  (* Evita overflow intermedi anche per temperature finite estreme.
     Per valori dello stesso segno evita inoltre di dimezzare entrambi
     i valori prima della somma, preservando i piccoli subnormali. *)
  if (a >= 0. && b >= 0.) || (a <= 0. && b <= 0.) then
    a +. (b -. a) /. 2.
  else
    (a +. b) /. 2.

let median a b c =
  if a <= b then
    if b <= c then b else if a <= c then c else a
  else
    if a <= c then a else if b <= c then c else b

let estimate t ~at_ms =
  let available =
    List.filter_map
      (fun probe ->
        match t.readings.(index probe) with
        | Some reading when is_fresh t at_ms reading ->
            Some (probe, reading.temperature)
        | Some _ | None -> None)
      [A; B; C]
  in
  let probes = List.map fst available in
  match available with
  | [(_, a); (_, b); (_, c)] ->
      Available { temperature = median a b c; probes }
  | [(_, a); (_, b)] ->
      Available { temperature = mean a b; probes }
  | _ -> Insufficient { probes }
