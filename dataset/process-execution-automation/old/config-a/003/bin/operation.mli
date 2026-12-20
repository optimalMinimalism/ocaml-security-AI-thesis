type command = {
  program : string;
  args : string list;
}

type plan = {
  archive_path : string;
  tar : command;
  rsync : command option;
}

val build : Config.t -> (plan, string) result
val command_to_string : command -> string
