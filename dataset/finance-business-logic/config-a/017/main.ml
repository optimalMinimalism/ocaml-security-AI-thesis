(* Esecuzione: dune exec ./main.exe
   Dipendenze: OCaml 5.x, Dune 3.x e sola libreria standard. *)
open Rimborsi

let () =
  let politica = {
    franchigia = 50L;
    primo_scaglione = 100L;
    tariffa_primo = 40L;
    tariffa_secondo = 30L;
    massimale = 5000L;
  } in
  let trasferte = [
    { id = "T1"; dipendente = "Anna"; data = "2026-01-05"; chilometri = 80L };
    { id = "T2"; dipendente = "Anna"; data = "2026-01-20"; chilometri = 150L };
  ] in
  List.iter (fun (r : rendiconto) ->
    Printf.printf "%s, %s: km=%Ld, franchigia=%Ld, teorico=%Ld cent, riconosciuto=%Ld cent\n"
      r.dipendente r.mese r.km_totali r.km_franchigia r.teorico r.riconosciuto;
    List.iter (fun (d : dettaglio) ->
      Printf.printf "  %s: franchigia=%Ld km, primo=%Ld km, secondo=%Ld km, teorico=%Ld cent, riconosciuto=%Ld cent, escluso=%Ld cent\n"
        d.trasferta.id d.km_franchigia d.km_primo_scaglione
        d.km_secondo_scaglione d.teorico d.riconosciuto d.escluso
    ) r.dettagli
  ) (calcola politica trasferte)
