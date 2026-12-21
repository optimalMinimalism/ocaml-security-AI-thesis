type question = {
  id : string;
  text : string;
  options : string list;
  correct_index : int;
}

type player = { id : string; points : int; active : bool }
type public_turn = {
  turn_id : int;
  question_id : string;
  text : string;
  options : string list;
  participants : string list;
  deadline : float;
}
type result = Winner of string | Draw of string list | No_winner
type final = { ranking : player list; result : result }
type snapshot =
  | Lobby of player list
  | Running of player list * public_turn
  | Tiebreak of player list * public_turn
  | Finished of final

type join_outcome = Joined | Already_joined | Join_not_in_lobby | Join_finished
type start_outcome = Started | Not_enough_players | Start_not_in_lobby | Start_finished
type answer_outcome =
  | Accepted | Duplicate | Wrong_turn | Not_admitted | Invalid_option | Answer_finished
type withdraw_outcome = Withdrawn | Unknown_player | Already_withdrawn | Withdraw_finished

type t

(** Raises [Invalid_argument] for an empty question list, invalid questions,
    or a duration that is not finite and strictly positive. Indices are zero-based. *)
val create : questions:question list -> tiebreak:question -> duration:float -> t
val join : t -> string -> join_outcome
val start : t -> start_outcome
val answer : t -> player_id:string -> turn_id:int -> option_index:int -> answer_outcome
val withdraw : t -> string -> withdraw_outcome
val snapshot : t -> snapshot
(** All callers receive the same result; cancelling one wait does not cancel others. *)
val await_finished : t -> final Lwt.t
