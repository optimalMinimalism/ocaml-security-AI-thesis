open Model

let obj = function `Assoc xs -> xs | _ -> invalid_arg "Oggetto JSON richiesto"
let intero = function `Int n -> n | _ -> invalid_arg "Intero JSON richiesto"
let stringa = function `String s -> s | _ -> invalid_arg "Stringa JSON richiesta"
let campo k xs = match List.assoc_opt k xs with
  | Some v -> v | None -> invalid_arg ("Campo mancante: " ^ k)
let campi ammessi xs =
  let visti = Hashtbl.create 8 in
  List.iter (fun (k, _) ->
    if not (List.mem k ammessi) || Hashtbl.mem visti k then
      invalid_arg ("Campo sconosciuto o duplicato: " ^ k);
    Hashtbl.add visti k ()
  ) xs
let decodifica f testo =
  match f (Yojson.Safe.from_string testo) with
  | Ok x -> x | Error e -> invalid_arg e
let configurazione testo =
  let c = decodifica config_of_yojson testo in Engine.controlla_config c; c
let snapshot testo = decodifica snapshot_of_yojson testo
let salva s = Yojson.Safe.to_string (snapshot_to_yojson s)
let crea cfg json =
  let xs = obj json in campi ["zone"] xs;
  let passi = match campo "zone" xs with
    | `List ps -> List.map (fun j ->
        let xs = obj j in campi ["zona"; "durata"] xs;
        let nome = stringa (campo "zona" xs) in
        let z = match List.find_opt (fun z -> z.nome = nome) cfg.zone with
          | Some z -> z | None -> invalid_arg ("Zona sconosciuta: " ^ nome) in
        let secondi = match List.assoc_opt "durata" xs with
          | None -> z.durata | Some n -> intero n in
        { zona = nome; secondi }
      ) ps
    | _ -> invalid_arg "zone deve essere una lista"
  in
  Engine.controlla_passi cfg passi; Crea passi
let rabbocco json =
  let xs = obj json in campi ["volume"] xs;
  Rabbocco (intero (campo "volume" xs))
let nome_fase = function
  | In_coda -> "in_coda" | Attivo -> "attivo" | Pausa_manuale -> "pausa"
  | Senza_acqua -> "sospeso" | Completato -> "completato" | Annullato -> "annullato"
let ciclo c = `Assoc [
  "id", `Int c.id;
  "stato", `String (nome_fase c.fase);
  "motivo_sospensione", (match c.fase with
    | Pausa_manuale -> `String "manuale" | Senza_acqua -> `String "acqua" | _ -> `Null);
  "zona_corrente", (if c.posizione < List.length c.passi then `String (passo c).zona else `Null);
  "secondi_residui", `Int c.residui;
  "volume_consumato", `Int c.consumato;
  "posizione", `Int c.posizione;
  "passi", `List (List.map passo_to_yojson c.passi)
]
let stato s errore = `Assoc [
  "servizio", `String (if errore = None then "operativo" else "errore_persistenza");
  "errore", (match errore with None -> `Null | Some e -> `String e);
  "revisione", `Int s.revisione;
  "serbatoio", `Assoc ["capacita", `Int s.configurazione.capacita; "volume", `Int s.volume];
  "prossimo_id", `Int s.prossimo_id;
  "cicli", `List (List.map ciclo s.cicli)
]
