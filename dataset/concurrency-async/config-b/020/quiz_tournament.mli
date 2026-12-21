type question = {
  id : string;
  text : string;
  options : string list;
  correct_index : int;
}

type player = { id : string; points : int; active : bool }
type standing = { player_id : string; points : int }
type result = Winner of string | Draw of string list | No_winner
type final = { ranking : standing list; result : result }

type public_turn = {
  turn_id : int;
  question_id : string;
  text : string;
  options : string list;
  participants : string list;
  answered : string list;
  deadline : float;
}

type phase = Lobby | Running of public_turn | Tiebreak of public_turn | Finished of final
type snapshot = { phase : phase; players : player list }

type join_outcome = Joined | Duplicate_player | Join_not_in_lobby | Join_finished
type start_outcome = Started | Not_enough_players | Start_not_in_lobby | Start_finished
type answer_outcome =
  | Accepted | Duplicate_answer | Out_of_turn | Not_admitted
  | Invalid_option | Answer_finished

type withdraw_outcome = Withdrawn | Unknown_player | Already_withdrawn | Withdraw_finished

type t

(** Raises [Invalid_argument] for an empty ordinary question list, an invalid
    duration, duplicate question identifiers, empty options, or an invalid
    correct answer index. Option indices are zero-based. *)
val create : questions:question list -> tiebreak:question -> duration:float -> t
val join : t -> player_id:string -> join_outcome
val start : t -> start_outcome
val answer : t -> player_id:string -> turn_id:int -> option_index:int -> answer_outcome
val withdraw : t -> player_id:string -> withdraw_outcome
val snapshot : t -> snapshot
val await_finished : t -> final Lwt.t

(** All operations and the Lwt event loop must run on the same domain. Deadline
    is an absolute Unix timestamp; timers use [Lwt_unix.sleep]. Events are
    ordered by event-loop processing, not by comparing timestamps in commands.
    Cancelling one [await_finished] promise does not cancel other waiters. *)
