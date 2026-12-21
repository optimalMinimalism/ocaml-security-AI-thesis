open Carosello

let mostra = function
  | Muovi (id, c) -> Printf.printf "Muovi %Ld: %s\n" id c.id
  | Acquisisci (id, c) -> Printf.printf "Acquisisci %Ld: %s\n" id c.id
  | Arresta -> print_endline "Arresta"
  | Avvio_rifiutato -> print_endline "Avvio rifiutato"
  | Campione_concluso (c, _) -> Printf.printf "Campione concluso: %s\n" c.id
  | Lotto_concluso r ->
      print_endline "Lotto concluso:";
      List.iter (fun (c, risultato) ->
        match risultato with
        | Misurato { media; numero_letture } ->
            Printf.printf "  %s: media %g (%d letture)\n" c.id media numero_letture
        | Non_misurato motivo -> Printf.printf "  %s: non misurato (%s)\n" c.id motivo
        | Non_elaborato -> Printf.printf "  %s: non elaborato\n" c.id) r.risultati

let () =
  let config = { assestamento = 10L; scadenza_movimento = 100L;
                 scadenza_lettura = 50L; tentativi_massimi = 2 } in
  let a = { id = "A"; posizione = 0; letture_richieste = 1 } in
  let b = { id = "B"; posizione = 1; letture_richieste = 1 } in
  let eventi = [ Avvia (0L, [a; b]); Posizione_raggiunta (1L, 1L);
    Tick 11L; Pausa 12L; Lettura (13L, 2L, Errore "sensore");
    Lettura (14L, 3L, Valore 2.); Riprendi 15L;
    Posizione_raggiunta (16L, 4L); Tick 26L;
    Lettura (27L, 5L, Valore 4.) ] in
  ignore (List.fold_left (fun stato evento ->
    let stato, effetti = applica stato evento in
    List.iter mostra effetti; stato) (crea config) eventi)
