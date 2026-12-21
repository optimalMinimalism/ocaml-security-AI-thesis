open Ricevitore_seriale

let () =
  let stato = crea { inattivita_ms = 100L } in
  let stato, _ = applica stato (Blocco (0L, Bytes.of_string "\xA5\x02\x00")) in
  let stato, messaggi = applica stato (Blocco (10L, Bytes.of_string "\x07OK")) in
  List.iter (fun m -> Printf.printf "canale=%d payload=%s\n" m.canale (Bytes.to_string m.payload)) messaggi;
  let stato, _ = applica stato (Blocco (20L, Bytes.of_string "\xA5\x03")) in
  let stato, _ = applica stato (Tick 120L) in
  let s = statistiche stato in
  Printf.printf "emessi=%Ld scartati=%Ld scadenze=%Ld parziale=%b\n"
    s.messaggi_emessi s.byte_scartati s.scadenze (parziale stato)
