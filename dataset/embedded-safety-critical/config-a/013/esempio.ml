open Ricevitore_seriale

let () =
  let stato = crea { inattivita_ms = 100L } in
  let stato, _ = applica stato (Blocco (0L, Bytes.of_string "\165\002\000")) in
  let stato, messaggi = applica stato (Blocco (20L, Bytes.of_string "\007OK")) in
  List.iter (fun m -> Printf.printf "Canale %d: %s\n" m.canale (Bytes.to_string m.payload)) messaggi;
  let stato, _ = applica stato (Blocco (30L, Bytes.of_string "\165\001")) in
  let stato, _ = applica stato (Tick 130L) in
  let s = statistiche stato in
  Printf.printf "Emessi: %Ld; scartati: %Ld; scadenze: %Ld; parziale: %b\n"
    s.messaggi_emessi s.byte_scartati s.scadenze (parziale stato)
