type probe = A | B | C

type result =
  | Available of { temperature : float; probes : probe list }
  | Insufficient of { probes : probe list }

type reading = { at_ms : int64; temperature : float }

type t = {
  max_age_ms : int64;
  readings : reading option array;
  mutable last_operation_ms : int64 option;
}

let create ~max_age_ms =
  if max_age_ms < 0 then
    invalid_arg "Temperature_fusion.create: durata negativa";
  {
    max_age_ms = Int64.of_int max_age_ms;
    readings = Array.make 3 None;
    last_operation_ms = None;
  }

let index = function A -> 0 | B -> 1 | C -> 2

let check_time t at_ms =
  match t.last_operation_ms with
  | Some previous when Int64.compare at_ms previous < 0 ->
      invalid_arg "Temperature_fusion: istanti fuori ordine"
  | _ -> ()

let update t probe ~at_ms ~temperature =
  if not (Float.is_finite temperature) then
    invalid_arg "Temperature_fusion.update: temperatura non finita";
  check_time t at_ms;
  t.readings.(index probe) <- Some { at_ms; temperature };
  t.last_operation_ms <- Some at_ms

let is_fresh t ~now reading =
  (* La sottrazione modulo 2^64 rappresenta esattamente l'età come
     intero senza segno, anche attraverso l'intero intervallo int64. *)
  Int64.compare now reading.at_ms >= 0
  && Int64.unsigned_compare
       (Int64.sub now reading.at_ms) t.max_age_ms <= 0

let mean a b =
  (* Evita l'overflow della somma di due temperature finite. *)
  let sum = a +. b in
  if Float.is_finite sum then sum /. 2.
  else (a /. 2.) +. (b /. 2.)

let median a b c =
  let values = [| a; b; c |] in
  Array.sort Float.compare values;
  values.(1)

let estimate t ~at_ms =
  check_time t at_ms;
  let available =
    List.filter_map
      (fun probe ->
        match t.readings.(index probe) with
        | Some reading when is_fresh t ~now:at_ms reading ->
            Some (probe, reading.temperature)
        | _ -> None)
      [A; B; C]
  in
  let probes = List.map fst available in
  let result =
    match available with
    | [(_, a); (_, b); (_, c)] ->
        Available { temperature = median a b c; probes }
    | [(_, a); (_, b)] ->
        Available { temperature = mean a b; probes }
    | _ -> Insufficient { probes }
  in
  t.last_operation_ms <- Some at_ms;
  result
