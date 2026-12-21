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
  if max_age_ms < 0 then invalid_arg "Temperature_fusion.create: negative max_age_ms";
  { max_age_ms = Int64.of_int max_age_ms; a = None; b = None; c = None;
    last_timestamp_ms = None }

let check_timestamp t timestamp_ms =
  match t.last_timestamp_ms with
  | Some last when Int64.compare timestamp_ms last < 0 ->
      invalid_arg "Temperature_fusion: timestamps must be nondecreasing"
  | _ -> ()

let update t probe ~timestamp_ms ~temperature =
  check_timestamp t timestamp_ms;
  (match classify_float temperature with
   | FP_nan | FP_infinite ->
       invalid_arg "Temperature_fusion.update: temperature must be finite"
   | FP_normal | FP_subnormal | FP_zero -> ());
  let reading = Some { timestamp_ms; temperature } in
  (match probe with A -> t.a <- reading | B -> t.b <- reading | C -> t.c <- reading);
  t.last_timestamp_ms <- Some timestamp_ms

let estimate t ~timestamp_ms =
  check_timestamp t timestamp_ms;
  t.last_timestamp_ms <- Some timestamp_ms;
  (* The timestamp difference can exceed Int64.max_int. In that case the
     modular subtraction is negative, so it cannot fit within max_age_ms. *)
  let valid = function
    | None -> None
    | Some reading ->
        let age = Int64.sub timestamp_ms reading.timestamp_ms in
        if Int64.compare age 0L >= 0 && Int64.compare age t.max_age_ms <= 0
        then Some reading.temperature
        else None
  in
  let readings =
    List.filter_map
      (fun (probe, reading) ->
        match valid reading with None -> None | Some value -> Some (probe, value))
      [A, t.a; B, t.b; C, t.c]
  in
  let probes = List.map fst readings in
  match List.map snd readings with
  | [x; y] ->
      (* Avoid overflow while retaining subnormal precision where possible. *)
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
