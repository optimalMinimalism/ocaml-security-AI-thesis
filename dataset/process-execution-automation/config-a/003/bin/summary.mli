type final_status =
  | Completed
  | Backup_failed
  | Copy_failed

val print_operation_result : Process_runner.result -> unit
val print_final : archive_path:string -> results:Process_runner.result list -> final_status -> unit
