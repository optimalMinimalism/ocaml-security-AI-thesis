type environment_variable = {
  name : string;
  value : string;
}

type task = {
  name : string;
  command : string;
  arguments : string list;
  working_directory : string option;
  environment : environment_variable list;
}

type workflow = {
  workflow : string;
  tasks : task list;
}

type task_status =
  | Exited of int
  | Signaled of int
  | Stopped of int

type task_result = {
  task : task;
  stdout : string;
  stderr : string;
  status : task_status;
}

let exit_code_of_status = function
  | Exited code -> code
  | Signaled signal -> 128 + signal
  | Stopped signal -> 128 + signal

let string_of_status = function
  | Exited code -> string_of_int code
  | Signaled signal -> Printf.sprintf "terminated by signal %d" signal
  | Stopped signal -> Printf.sprintf "stopped by signal %d" signal
