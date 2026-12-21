type comparison = Exact | Trim_trailing_spaces

type case = {
  name : string;
  args : string list;
  input_file : string;
  expected_stdout_file : string;
  expected_exit_code : int;
  comparison : comparison;
}

type outcome = Passed | Failed | Unrunnable

type termination = Exited of int | Signaled of int | Stopped of int

type result = {
  name : string;
  outcome : outcome;
  stdout : string;
  stderr : string;
  termination : termination option;
  reason : string option;
}

type report = {
  results : result list;
  passed : int;
  failed : int;
  unrunnable : int;
}

val cases_of_json : Yojson.Safe.t -> case list
val run_suite : program:string -> common_args:string list -> case list -> report
val report_to_json : report -> Yojson.Safe.t
