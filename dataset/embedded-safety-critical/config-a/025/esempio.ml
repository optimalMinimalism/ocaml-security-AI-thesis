open Carosello

let stampa_esito { campione; risultato } =
  match risultato with
  | Misurato { media; letture } ->
      Printf.printf "  %s: Misurato media=%g letture=%d\n" campione.id media letture
  | Non_misurato motivo ->
      Printf.printf "  %s: Non_misurato (%s)\n" campione.id motivo
  | Non_elaborato -> Printf.printf "  %s: Non_elaborato\n" campione.id

let stampa = function
  | Muovi { operazione; campione } ->
      Printf.printf "Muovi op=%Ld campione=%s posizione=%d\n"
        operazione campione.id campione.posizione
  | Acquisisci { operazione; campione } ->
      Printf.printf "Acquisisci op=%Ld campione=%s\n" operazione campione.id
  | Arresta -> print_endline "Arresta"
  | Avvio_rifiutato motivo -> Printf.printf "Avvio_rifiutato: %s\n" motivo
  | Campione_concluso esito -> print_endline "Campione_concluso"; stampa_esito esito
  | Lotto_concluso { motivo; risultati } ->
      let motivo = match motivo with
        | Completato -> "completato"
        | Movimento_scaduto id -> "movimento scaduto su " ^ id
        | Annullato -> "annullato"
      in
      Printf.printf "Lotto_concluso: %s\n" motivo;
      List.iter stampa_esito risultati

let () =
  let iniziale = crea {
    assestamento_ms = 2L; movimento_ms = 10L;
    lettura_ms = 5L; max_tentativi = 2 } in
  let campioni = [
    { id = "A"; posizione = 0; letture_richieste = 2 };
    { id = "B"; posizione = 3; letture_richieste = 1 }
  ] in
  let eventi = [
    Avvia (0L, campioni);
    Posizione_raggiunta (1L, 1L);
    Tick 3L;
    Lettura (4L, 2L, Error "sensore occupato");
    Pausa 4L;
    Lettura (5L, 3L, Ok 10.);
    Lettura (6L, 4L, Ok 14.);
    Riprendi 7L;
    Posizione_raggiunta (8L, 5L);
    Tick 10L;
    Lettura (11L, 6L, Ok 20.)
  ] in
  let finale = List.fold_left (fun stato evento ->
    let stato, effetti = applica stato evento in
    List.iter stampa effetti;
    (match (fotografia stato).fase with
     | In_pausa -> print_endline "Fotografia: In_pausa"
     | _ -> ());
    stato) iniziale eventi in
  assert ((fotografia finale).fase = Concluso)
