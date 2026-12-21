open Engine
let obj = function `Assoc xs -> xs | _ -> invalid "oggetto JSON atteso"
let list = function `List xs -> xs | _ -> invalid "lista JSON attesa"
let int = function `Int x -> x | _ -> invalid "intero JSON fuori intervallo o non valido"
let string = function `String x -> x | _ -> invalid "stringa JSON attesa"
let field name xs = match List.assoc_opt name xs with
  | Some v -> v | None -> invalid ("campo mancante: " ^ name)
let fields allowed xs =
  let names = List.map fst xs in
  if List.length names <> List.length (List.sort_uniq String.compare names) then
    invalid "campi JSON duplicati";
  List.iter (fun k -> if not (List.mem k allowed) then invalid ("campo sconosciuto: " ^ k)) names
let parse text = try Yojson.Safe.from_string text with Yojson.Json_error s -> invalid s
let text = Yojson.Safe.to_string
let config json =
  let xs = obj json in
  fields ["zone"; "capacita_ml"; "volume_iniziale_ml"] xs;
  let zones = field "zone" xs |> list |> List.map (fun json ->
    let z = obj json in
    fields ["nome"; "portata_ml_s"; "durata_predefinita_s"] z;
    { name = string (field "nome" z); rate = int (field "portata_ml_s" z);
      default = int (field "durata_predefinita_s" z) }) in
  let cfg = { zones; capacity = int (field "capacita_ml" xs);
              initial = int (field "volume_iniziale_ml" xs) } in
  validate_config cfg; cfg
let config_json cfg = `Assoc [
  "zone", `List (List.map (fun z -> `Assoc ["nome", `String z.name;
    "portata_ml_s", `Int z.rate; "durata_predefinita_s", `Int z.default]) cfg.zones);
  "capacita_ml", `Int cfg.capacity; "volume_iniziale_ml", `Int cfg.initial]
let steps cfg json =
  let xs = obj json in fields ["zone"] xs;
  field "zone" xs |> list |> List.map (fun json ->
    let x = obj json in fields ["zona"; "durata_s"] x;
    let name = string (field "zona" x) in
    let z = zone cfg name in
    { zone = name; seconds = match List.assoc_opt "durata_s" x with
      | None -> z.default | Some v -> int v })
let status_name = function
  | Queued -> "in_coda" | Running -> "in_esecuzione" | Manual -> "pausa_manuale"
  | Water -> "sospeso_acqua" | Completed -> "completato" | Cancelled -> "annullato"
let status = function
  | "in_coda" -> Queued | "in_esecuzione" -> Running | "pausa_manuale" -> Manual
  | "sospeso_acqua" -> Water | "completato" -> Completed | "annullato" -> Cancelled
  | _ -> invalid "stato ciclo sconosciuto"
let step_json st = `Assoc ["zona", `String st.zone; "durata_s", `Int st.seconds]
let cycle_json c = `Assoc [
  "id", `Int c.id; "stato", `String (status_name c.status);
  "motivo_sospensione", (match c.status with Manual -> `String "manuale"
    | Water -> `String "acqua_insufficiente" | _ -> `Null);
  "zone", `List (List.map step_json c.steps);
  "indice_zona", `Int c.index;
  "zona_corrente", (if c.index < List.length c.steps then `String (current c).zone else `Null);
  "secondi_residui", `Int c.remaining; "consumato_ml", `Int c.consumed]
let queue_json s = `List (List.map (fun c -> `Int c.id) (queue s))
let snapshot cfg s = `Assoc [
  "versione", `Int 1; "configurazione", config_json cfg;
  "volume_ml", `Int s.volume; "prossimo_id", `Int s.next_id;
  "coda", queue_json s; "cicli", `List (List.map cycle_json s.cycles)]
let restore cfg json =
  let xs = obj json in
  fields ["versione"; "configurazione"; "volume_ml"; "prossimo_id"; "coda"; "cicli"] xs;
  if int (field "versione" xs) <> 1 then invalid "versione snapshot non supportata";
  if config (field "configurazione" xs) <> cfg then invalid "configurazione cambiata";
  let cycles = field "cicli" xs |> list |> List.map (fun json ->
    let c = obj json in
    fields ["id"; "stato"; "motivo_sospensione"; "zone"; "indice_zona";
            "zona_corrente"; "secondi_residui"; "consumato_ml"] c;
    let steps = field "zone" c |> list |> List.map (fun json ->
      let st = obj json in fields ["zona"; "durata_s"] st;
      { zone = string (field "zona" st); seconds = int (field "durata_s" st) }) in
    { id = int (field "id" c); status = status (string (field "stato" c)); steps;
      index = int (field "indice_zona" c); remaining = int (field "secondi_residui" c);
      consumed = int (field "consumato_ml" c) }) in
  let s = { volume = int (field "volume_ml" xs);
            next_id = int (field "prossimo_id" xs); cycles } in
  validate_state cfg s;
  let ids = field "coda" xs |> list |> List.map int in
  if ids <> List.map (fun c -> c.id) (queue s) then invalid "ordine coda non valido";
  (* Verifica anche i campi derivati senza affidarsi ad essi. *)
  List.iter2 (fun raw c ->
    let raw = obj raw and canonical = obj (cycle_json c) in
    List.iter (fun k -> if field k raw <> field k canonical then
      invalid ("campo derivato incoerente: " ^ k)) ["motivo_sospensione"; "zona_corrente"])
    (list (field "cicli" xs)) cycles;
  s
let service_json cfg s error = `Assoc [
  "servizio", `String (if error = None then "operativo" else "errore_persistenza");
  "errore", (match error with None -> `Null | Some e -> `String e);
  "capacita_ml", `Int cfg.capacity; "volume_ml", `Int s.volume;
  "prossimo_id", `Int s.next_id; "coda", queue_json s;
  "cicli", `List (List.map cycle_json s.cycles)]
let error s = `Assoc ["errore", `String s]
