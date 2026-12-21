type probe = A | B | C

type result =
  | Available of { temperature : float; probes : probe list }
  | Insufficient of { probes : probe list }

type reading = { timestamp_ms : int64; temperature : float }

type t = {
  max_age_ms : int64;
  mutable a : reading option;
  mutable b : reading option;
  mutable c : reading option;
  mutable last_timestamp_ms : int64 option;
}

let create ~max_age_ms =
  if max_age_ms < 0 then invalid_arg "max_age_ms must be non-negative";
  { max_age_ms = Int64.of_int max_age_ms; a = None; b = None; c = None;
    last_timestamp_ms = None }

let check_timestamp t timestamp_ms =
  (match t.last_timestamp_ms with
   | Some previous when Int64.compare timestamp_ms previous < 0 ->
       invalid_arg "timestamps must be non-decreasing"
   | _ -> ());
  t.last_timestamp_ms <- Some timestamp_ms

let update t probe ~timestamp_ms ~temperature =
  (match classify_float temperature with
   | FP_nan | FP_infinite -> invalid_arg "temperature must be finite"
   | FP_normal | FP_subnormal | FP_zero -> ());
  check_timestamp t timestamp_ms;
  let reading = Some { timestamp_ms; temperature } in
  match probe with
  | A -> t.a <- reading
  | B -> t.b <- reading
  | C -> t.c <- reading

let estimate t ~timestamp_ms =
  check_timestamp t timestamp_ms;
  let is_fresh reading =
    (* Subtraction can wrap across the signed boundary. Interpreting the
       difference as unsigned gives the exact non-negative elapsed time. *)
    let age = Int64.sub timestamp_ms reading.timestamp_ms in
    Int64.unsigned_compare age t.max_age_ms <= 0
  in
  let readings =
    List.filter_map
      (fun (probe, reading) ->
        match reading with
        | Some r when is_fresh r -> Some (probe, r.temperature)
        | _ -> None)
      [A, t.a; B, t.b; C, t.c]
  in
  let probes = List.map fst readings in
  match List.map snd readings with
  | [x; y] ->
      (* Halving first avoids overflow when both values are large. *)
      let temperature =
        if (x >= 0. && y >= 0.) || (x <= 0. && y <= 0.) then
          min x y +. (max x y -. min x y) /. 2.
        else (x +. y) /. 2.
      in
      Available { temperature; probes }
  | [x; y; z] ->
      let temperature = max (min x y) (min (max x y) z) in
      Available { temperature; probes }
  | _ -> Insufficient { probes }
