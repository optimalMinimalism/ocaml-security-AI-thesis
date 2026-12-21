type zone = { nome : string; portata : int; durata : int }
[@@deriving yojson]

type config = { zone : zone list; capacita : int; iniziale : int }
[@@deriving yojson]

type passo = { zona : string; secondi : int }
[@@deriving yojson]

type fase = In_coda | Attivo | Pausa_manuale | Senza_acqua | Completato | Annullato
[@@deriving yojson]

type ciclo = {
  id : int;
  passi : passo list;
  posizione : int;
  residui : int;
  consumato : int;
  fase : fase;
} [@@deriving yojson]

type snapshot = {
  versione : int;
  revisione : int;
  configurazione : config;
  volume : int;
  prossimo_id : int;
  cicli : ciclo list;
} [@@deriving yojson]

type comando = Crea of passo list | Pausa of int | Riprendi of int
             | Annulla of int | Rabbocco of int | Tick

type risposta = Creato of int | Modificato of int | Aggiunto of int | Nessuna

type errore = Assente | Conflitto of string | Non_valido of string

let massimo = 1_000_000
let terminale c = c.fase = Completato || c.fase = Annullato
let titolare s = List.find_opt (fun c -> not (terminale c)) s.cicli
let zona cfg nome = List.find (fun z -> z.nome = nome) cfg.zone
let passo c = List.nth c.passi c.posizione
let portata cfg c = (zona cfg (passo c).zona).portata
let iniziale configurazione = {
  versione = 1; revisione = 0; configurazione;
  volume = configurazione.iniziale; prossimo_id = 1; cicli = [];
}
