open Carosello

let mostra_risultato = function
  | Misurato { media; numero_letture } -> Printf.sprintf "misurato media=%g letture=%d" media numero_letture
  | Non_misurato s -> "non misurato: " ^ s
  | Non_elaborato -> "non elaborato"
let mostra_effetto = function
  | Muovi (id, c) -> Printf.printf "Muovi %Ld: %s posizione %d\n" id c.id c.posizione
  | Acquisisci (id, c) -> Printf.printf "Acquisisci %Ld: %s\n" id c.id
  | Arresta -> print_endline "Arresta"
  | Avvio_rifiutato -> print_endline "Avvio rifiutato"
  | Campione_concluso (c, r) -> Printf.printf "Campione %s: %s\n" c.id (mostra_risultato r)
  | Lotto_concluso r ->
      let motivo = match r.motivo with Completato -> "completato" | Movimento_scaduto id -> "movimento scaduto: " ^ id | Annullato -> "annullato" in
      Printf.printf "Lotto %s\n" motivo;
      List.iter (fun (c, risultato) -> Printf.printf "  %s: %s\n" c.id (mostra_risultato risultato)) r.risultati

let () =
  let config = { assestamento_ms = 10L; scadenza_movimento_ms = 100L; scadenza_lettura_ms = 50L; tentativi_massimi = 2 } in
  let campioni = [ { id = "A"; posizione = 0; letture_richieste = 1 }; { id = "B"; posizione = 1; letture_richieste = 1 } ] in
  let eventi = [ Avvia (0L, campioni); Posizione_raggiunta (1L, 1L); Tick 11L;
    Pausa 12L; Lettura (13L, 2L, Errore "sensore"); Lettura (14L, 3L, Valore 4.);
    Riprendi 15L; Posizione_raggiunta (16L, 4L); Tick 26L; Lettura (27L, 5L, Valore 6.) ] in
  ignore (List.fold_left (fun stato evento ->
    let stato, effetti = applica stato evento in List.iter mostra_effetto effetti; stato
  ) (crea config) eventi)
