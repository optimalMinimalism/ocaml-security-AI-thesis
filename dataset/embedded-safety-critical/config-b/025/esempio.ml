open Carosello

let descrivi_esito = function
  | Misurato { media; numero_letture } ->
      Printf.sprintf "Misurato media=%g letture=%d" media numero_letture
  | Non_misurato motivo -> "Non_misurato: " ^ motivo
  | Non_elaborato -> "Non_elaborato"

let stampa_risultato r =
  Printf.printf "  %s: %s\n" r.campione.id (descrivi_esito r.esito)

let stampa = function
  | Muovi { operazione; campione } ->
      Printf.printf "Muovi %Ld: %s posizione=%d\n"
        operazione campione.id campione.posizione
  | Acquisisci { operazione; campione } ->
      Printf.printf "Acquisisci %Ld: %s\n" operazione campione.id
  | Arresta -> print_endline "Arresta"
  | Avvio_rifiutato -> print_endline "Avvio_rifiutato"
  | Campione_concluso r ->
      print_endline "Campione_concluso"; stampa_risultato r
  | Lotto_concluso r ->
      let motivo = match r.motivo with
        | Completato -> "completato"
        | Movimento_scaduto id -> "movimento scaduto: " ^ id
        | Annullato -> "annullato"
      in
      Printf.printf "Lotto_concluso: %s\n" motivo;
      List.iter stampa_risultato r.risultati

let () =
  let stato = ref (crea {
    assestamento_ms = 10L; movimento_ms = 100L;
    lettura_ms = 20L; max_tentativi = 2
  }) in
  let invia evento =
    let nuovo, effetti = applica !stato evento in
    stato := nuovo;
    List.iter stampa effetti
  in
  invia (Avvia (0L, [
    { id = "A"; posizione = 0; letture = 2 };
    { id = "B"; posizione = 1; letture = 1 }
  ]));
  invia (Posizione_raggiunta (1L, 1L));
  invia (Tick 11L);
  invia (Lettura (12L, 2L, Error "sensore occupato"));
  invia (Pausa 13L);
  invia (Lettura (14L, 3L, Ok 10.));
  invia (Lettura (15L, 4L, Ok 14.));
  (match (fotografia !stato).fase with
   | In_pausa -> print_endline "In pausa, nessuna operazione pendente"
   | _ -> failwith "Pausa attesa");
  invia (Riprendi 20L);
  invia (Posizione_raggiunta (21L, 5L));
  invia (Tick 31L);
  invia (Lettura (32L, 6L, Ok 20.))
