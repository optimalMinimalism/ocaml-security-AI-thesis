type player_id = string
type turn_id = int

type question = {
  id : string;
  text : string;
  options : string list;
  correct_index : int;
}

type player = {
  id : player_id;
  points : int;
  active : bool;
}

type standing = { player_id : player_id; points : int }

type outcome = Winner of player_id | Draw of player_id list | No_winner

type final_result = { ranking : standing list; outcome : outcome }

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
  deadline_unix : float;
}

type phase =
  | Lobby
  | Running of public_round
  | Tiebreak of public_round
  | Finished of final_result

type snapshot = { phase : phase; players : player list }

type command_result =
  | Joined
  | Started
  | Answer_accepted
  | Withdrawn
  | Already_joined
  | Unknown_player
  | Already_withdrawn
  | Not_in_lobby
  | Not_enough_players
  | No_open_round
  | Wrong_turn
  | Not_eligible
  | Duplicate_answer
  | Invalid_option
  | Tournament_finished

type t

(** Valida domande, identificatori delle domande univoci e durata finita
    strettamente positiva. Gli indici delle opzioni partono da zero. *)
val create :
  questions:question list ->
  tiebreak:question ->
  duration_seconds:float ->
  (t, string) result

(** Tutte le operazioni devono essere invocate sullo stesso event loop Lwt.
    I comandi sono atomici: non sospendono e non eseguono callback utente.
    Il comando elaborato prima prevale, anche rispetto alla scadenza.
    Gli identificatori dei giocatori, inclusi quelli ritirati, non si riusano. *)
val join : t -> player_id -> command_result
val start : t -> command_result
val answer : t -> player_id -> turn_id -> int -> command_result
val withdraw : t -> player_id -> command_result
val snapshot : t -> snapshot

(** Ogni chiamata restituisce una vista protetta della medesima promessa:
    annullare un'attesa non annulla il torneo o le altre attese. *)
val await_finished : t -> final_result Lwt.t
