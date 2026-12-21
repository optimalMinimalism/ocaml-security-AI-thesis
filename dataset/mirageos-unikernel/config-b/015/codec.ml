open Engine
open Yojson.Basic.Util

let field j k = member k j
let int j k = field j k |> to_int
let str j k = field j k |> to_string
let positive n = if n <= 0 then failwith "atteso intero positivo" else n
let config j =
  let capacita = positive (int j "capacita_ml") in
  let iniziale = int j "volume_iniziale_ml" in
  if iniziale < 0 || iniziale > capacita then failwith "volume iniziale non valido";
  let zone = field j "zone" |> to_list |> List.map (fun z ->
    { nome = str z "nome"; portata = positive (int z "portata_ml_s");
      durata = positive (int z "durata_predefinita_s") }) in
  if zone = [] || List.exists (fun z -> z.nome = "") zone then failwith "zone non valide";
  let nomi = List.map (fun z -> z.nome) zone in
  if List.length (List.sort_uniq String.compare nomi) <> List.length nomi then failwith "zone duplicate";
  { zone; capacita; iniziale }
let passo_json p = `Assoc ["zona", `String p.zona; "durata_s", `Int p.durata]
let fase_string = function
  | Attesa -> "in_coda" | Attivo -> "attivo" | Pausa -> "pausa_manuale"
  | Acqua -> "mancanza_acqua" | Completato -> "completato" | Annullato -> "annullato"
let fase = function
  | "in_coda" -> Attesa | "attivo" -> Attivo | "pausa_manuale" -> Pausa
  | "mancanza_acqua" -> Acqua | "completato" -> Completato | "annullato" -> Annullato
  | _ -> failwith "fase sconosciuta"
let ciclo_json c =
  let zona_corrente = if terminale c.fase && c.fase = Completato then `Null else `String (passo c).zona in
  `Assoc ["id", `Int c.id; "stato", `String (fase_string c.fase);
          "motivo_sospensione", (match c.fase with Pausa -> `String "manuale" | Acqua -> `String "acqua" | _ -> `Null);
          "zona_corrente", zona_corrente; "secondi_residui", `Int c.residui;
          "volume_consumato_ml", `Int c.consumato; "indice", `Int c.indice;
          "passi", `List (List.map passo_json c.passi)]
let stato_json cfg s =
  `Assoc ["versione", `Int 1; "capacita_ml", `Int cfg.capacita;
          "volume_ml", `Int s.volume; "prossimo_id", `Int s.prossimo_id;
          "cicli", `List (List.map ciclo_json s.cicli)]
let passo_input cfg j =
  let zona_nome = str j "zona" in
  let z = match zona cfg zona_nome with Some z -> z | None -> failwith "zona sconosciuta" in
  let durata = match field j "durata_s" with `Null -> z.durata | x -> to_int x in
  { zona = zona_nome; durata = positive durata }
let ciclo_snapshot cfg j =
  let passi = field j "passi" |> to_list |> List.map (passo_input cfg) in
  let c = { id = int j "id"; passi; indice = int j "indice";
            residui = int j "secondi_residui"; consumato = int j "volume_consumato_ml";
            fase = fase (str j "stato") } in
  if c.id <= 0 || passi = [] || c.indice < 0 || c.indice >= List.length passi || c.consumato < 0 then failwith "ciclo snapshot non valido";
  if c.fase = Completato then (if c.residui <> 0 then failwith "residui non validi")
  else if c.residui <= 0 || c.residui > (passo c).durata then failwith "residui non validi";
  c
let snapshot cfg j =
  if int j "versione" <> 1 || int j "capacita_ml" <> cfg.capacita then failwith "snapshot incompatibile";
  let s = { volume = int j "volume_ml"; prossimo_id = int j "prossimo_id";
            cicli = field j "cicli" |> to_list |> List.map (ciclo_snapshot cfg) } in
  if s.volume < 0 || s.volume > cfg.capacita || s.prossimo_id <= 0 then failwith "snapshot non valido";
  let rec controlla ultimo turno = function
    | [] -> ()
    | c :: cs ->
        if c.id <= ultimo || c.id >= s.prossimo_id then failwith "identificativi snapshot non validi";
        let turno = if terminale c.fase then turno else if not turno then (
          if c.fase = Attesa then failwith "turno snapshot non valido"; true
        ) else (if c.fase <> Attesa then failwith "coda snapshot non valida"; true) in
        controlla c.id turno cs
  in
  controlla 0 false s.cicli; s
