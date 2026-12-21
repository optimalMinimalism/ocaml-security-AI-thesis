type stream = Stdout | Stderr

type tool = {
  name : string;
  program : string;
  args : string list;
  cwd : string;
  version_stream : stream;
}

type result_status =
  | Exited of int
  | Signaled of int
  | Stopped of int
  | Start_error of string
  | Collection_error of string

type result = {
  name : string;
  version : string option;
  stdout : string;
  stderr : string;
  status : result_status;
}

val config_of_json : Yojson.Basic.t -> tool list
val report_to_json : result list -> Yojson.Basic.t
val run : tool list -> result list
