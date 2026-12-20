open Thermal_cycle

let get = function
  | Ok value -> value
  | Error message -> failwith message

let substate_name = function
  | Ramp -> "Rampa"
  | Stabilization -> "Stabilizzazione"
  | Holding -> "Mantenimento"

let reason_name = function
  | Operator_pause -> "operatore"
  | Probes_unavailable -> "sonde"

let event_name = function
  | Cycle_started -> "Avvio ciclo"
  | Phase_started p -> "Avvio fase " ^ p.definition.name
  | Substate_changed e ->
      Printf.sprintf "Fase %d/%s -> fase %d/%s"
        e.from_phase (substate_name e.from_substate)
        e.to_phase (substate_name e.to_substate)
  | Suspended reasons ->
      "Sospensione: " ^ String.concat "," (List.map reason_name reasons)
  | Resumed -> "Ripresa"
  | Phase_completed p -> "Completata fase " ^ p.definition.name
  | Cycle_completed -> "Completato ciclo"

let optional_float = function
  | None -> "-"
  | Some value -> Printf.sprintf "%.2f" value

let show label (s : snapshot) events =
  let status = match s.status with
    | Inactive -> "Inattivo"
    | Active -> "Attivo"
    | Completed -> "Completato"
  in
  let phase = match s.phase with
    | None -> "-"
    | Some p -> p.definition.name
  in
  let mode = match s.substate with
    | None -> "-"
    | Some mode -> substate_name mode
  in
  Printf.printf
    "%s: tick=%d %s fase=%s %s misura=%s rif=%s stab=%d hold=%d sosp=[%s] heater=%b fan=%b\n"
    label s.tick status phase mode
    (optional_float s.process_temperature) (optional_float s.reference)
    s.stabilization_count s.holding_count
    (String.concat "," (List.map reason_name s.suspension_reasons))
    s.heater s.fan;
  List.iter (fun event -> Printf.printf "  %s\n" (event_name event)) events

let () =
  let config = {
    tick_period_ms = 1000;
    max_reading_age_ticks = 2;
    enabled_probes = ["A"; "B"];
    deadband = 0.2;
  } in
  let make_phase name target = {
    name; target; rate = 100.; tolerance = 0.5;
    stabilization_ticks = 1; holding_ticks = 2;
  } in
  let initial = get (create config [make_phase "Prima" 20.; make_phase "Seconda" 22.]) in
  show "Inizio" (snapshot initial) [];
  let readings value = Readings ["A", value; "B", value] in
  let commands = [
    "Letture iniziali", readings 20.;
    "Avvio", Start;
    "Fine rampa", Tick;
    "Ingresso mantenimento", Tick;
    "Pausa operatore", Pause;
    "Letture scadute e pausa sovrapposta", Tick;
    "Rimuove solo la pausa operatore", Resume;
    "Letture disponibili: ripresa automatica", readings 20.;
    "Primo tick di mantenimento", Tick;
    "Misura fuori banda", readings 23.;
    "Ritorno a stabilizzazione, hold conservato", Tick;
    "Misura nuovamente in banda", readings 20.;
    "Nuovo ingresso mantenimento", Tick;
    "Fine prima fase, nuova rampa ferma", Tick;
    "Letture seconda fase", readings 22.;
    "Fine seconda rampa", Tick;
    "Secondo mantenimento", Tick;
    "Aggiornamento letture", readings 22.;
    "Seconda fase hold=1", Tick;
    "Completamento", Tick;
  ] in
  let final = List.fold_left (fun state (label, command) ->
    let next, picture, events = get (step state command) in
    show label picture events;
    next
  ) initial commands in
  match (snapshot final).status with
  | Completed -> print_endline "Esempio terminato correttamente."
  | _ -> failwith "Il ciclo non è terminato"
