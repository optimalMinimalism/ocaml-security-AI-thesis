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

type task_result = {
  task : task;
  stdout : string;
  stderr : string;
  exit_code : int;
}
