(** Torneo confinato a un solo event loop Lwt e a un solo dominio OCaml.
    I comandi sono sincroni: ogni chiamata viene elaborata atomicamente,
    senza yield. Le chiamate da domini o thread differenti non sono ammesse. *)

type player_id = string
type turn_id = int

type question = {
  question_id : string;
  text : string;
  options : string list;
  correct_index : int;
}

type player = {
  player_id : player_id;
  score : int;
  active : bool;
}

type public_question = {
  question_id : string;
  text : string;
  options : string list;
}

type public_round = {
  turn_id : turn_id;
  question : public_question;
  participants : player_id list;
  answered : player_id list;
  duration_seconds : float;
  opened_at : float;
  deadline : float;
}
(** [opened_at] e [deadline] sono timestamp Unix per l'interfaccia.
    La chiusura effettiva usa [Lwt_unix.sleep duration_seconds], non polling
    del clock. L'elenco [answered] non rivela le risposte selezionate. *)

type outcome =
  | Winner of player_id
  | Draw of player_id list
  | No_winner

type final_result = {
  ranking : player list;
  outcome : outcome;
}
(** Solo giocatori attivi, ordinati per punti decrescenti e poi per
    identificatore con [String.compare]. Lo spareggio non cambia i punti. *)

type phase =
  | Lobby
  | Running of public_round
  | Tiebreak of public_round
  | Finished of final_result

type snapshot = {
  phase : phase;
  players : player list;
}
(** [players] include anche i ritirati, ordinati per identificatore. *)

type command_result =
  | Joined
  | Started
  | Answer_accepted
  | Withdrawn
  | Already_joined
  | Not_in_lobby
  | Not_enough_players
  | Unknown_player
  | Already_withdrawn
  | Wrong_turn
  | Not_admitted
  | Duplicate_answer
  | Invalid_option
  | Tournament_finished

type t

val create :
  questions:question list ->
  tiebreak:question ->
  duration:float ->
  (t, string) result
(** Richiede almeno una domanda ordinaria, identificatori di domanda
    distinti, opzioni non vuote, indici validi e durata finita positiva.
    Gli indici delle opzioni partono da zero. *)

val join : t -> player_id -> command_result
(** Un identificatore già usato non può essere reiscritto, nemmeno dopo
    un ritiro. Le iscrizioni sono possibili soltanto in Lobby. *)

val start : t -> command_result
val answer : t -> player_id -> turn_id:turn_id -> option_index:int -> command_result
(** Ordine dei controlli: Finished, turno, ammissione, duplicato, indice.
    Un indice non valido non registra alcuna risposta. La risposta che
    completa il turno è accettata prima della transizione immediata. *)

val withdraw : t -> player_id -> command_result
(** In Lobby non avvia né conclude il torneo. Durante il torneo rimuove
    anche l'eventuale risposta corrente e può concludere immediatamente. *)

val snapshot : t -> snapshot
val await_finished : t -> final_result Lwt.t
(** Ogni chiamata restituisce una vista protetta della stessa promessa:
    cancellare un'attesa non annulla il torneo o le altre attese. *)
