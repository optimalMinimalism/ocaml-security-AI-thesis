type version_stream = Stdout | Stderr

type tool = {
  name : string;
  program : string;
  args : string list;
  cwd : string;
  version_stream : version_stream;
}

type config = tool list

type outcome =
  | Launch_failed of string
  | Exited of int
  | Signaled of int
  | Stopped of int

type entry = {
  name : string;
  version : string option;
  stdout : string;
  stderr : string;
  outcome : outcome;
}

type report = entry list

val config_of_json : Yojson.Safe.t -> (config, string) result
val run : config -> report
val report_to_json : report -> Yojson.Safe.t
