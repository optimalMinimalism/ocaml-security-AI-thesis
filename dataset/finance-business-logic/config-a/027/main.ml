open Rimborsi

let politica : politica = {
  franchigia_mensile_km = 100L;
  primo_scaglione_km = 50L;
  tariffa_primo_centesimi = 30L;
  tariffa_secondo_centesimi = 20L;
  massimale_mensile_centesimi = 2000L;
}

(* Input volutamente fuori ordine cronologico. *)
let trasferte : trasferta list = [
  { id = "T002"; dipendente = "Ada"; data = "2026-12-10"; km = 100L };
  { id = "T001"; dipendente = "Ada"; data = "2026-12-02"; km = 120L };
]

let stampa (r : rendiconto) =
  Printf.printf
    "%s %s: km=%Ld franchigia=%Ld teorico=%Ld riconosciuto=%Ld cent\n"
    r.dipendente r.mese r.km_totali r.km_franchigia
    r.rimborso_teorico r.rimborso_riconosciuto;
  List.iter
    (fun (d : dettaglio) ->
      Printf.printf
        "  %s %s: km=%Ld franchigia=%Ld primo=%Ld secondo=%Ld teorico=%Ld riconosciuto=%Ld escluso=%Ld cent\n"
        d.trasferta.id d.trasferta.data d.trasferta.km
        d.km_franchigia d.km_primo_scaglione d.km_secondo_scaglione
        d.importo_teorico d.importo_riconosciuto d.escluso_dal_massimale)
    r.dettagli

let () =
  try List.iter stampa (calcola politica trasferte) with
  | Invalid_argument messaggio ->
      prerr_endline messaggio;
      exit 1
  | Overflow contesto ->
      prerr_endline ("Overflow: " ^ contesto);
      exit 1
