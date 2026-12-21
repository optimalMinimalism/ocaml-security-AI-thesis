type command = { executable : string; args : string list }

type config = {
  current : string;
  active_pid : int;
  candidate : string;
  prepare : command;
  start : command;
  check : command;
  main_port : int;
  test_port : int;
  check_interval : float;
  check_timeout : float;
  stop_timeout : float;
  log_dir : string;
}

type phase = Preparation | Test | Activation | Rollback | Finished

type event = {
  phase : phase;
  message : string;
  stdout : string;
  stderr : string;
}

type outcome = Published | Candidate_rejected | Previous_restored | Restore_failed

type report = {
  outcome : outcome;
  current_release : string option;
  active_pid : int option;
  events : event list;
}

val publish : config -> report Lwt.t
