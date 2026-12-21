type command = { executable : string; args : string list }

type phase = Initial | Preparation | Trial | Switching | Main | Rollback | Finished

type outcome = Published | Candidate_rejected | Restored | Restore_failed

type event = { phase : phase; message : string }

type config = {
  current : string;
  active_pid : int;
  candidate : string;
  prepare : command;
  start : command;
  check : command;
  main_port : int;
  trial_port : int;
  check_interval : float;
  check_timeout : float;
  stop_timeout : float;
  log_dir : string;
}

type report = {
  outcome : outcome;
  current_target : string option;
  active_pid : int option;
  events : event list;
}

val publish : config -> report Lwt.t
