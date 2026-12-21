type comparison = Exact | Trim_trailing_spaces

type case = {
  name : string;
  args : string list;
  input_file : string;
  expected_stdout_file : string;
  expected_exit_code : int;
  comparison : comparison;
}

val cases_of_json : Yojson.Basic.t -> case list
val run_suite : program:string -> common_args:string list -> case list -> Yojson.Basic.t
