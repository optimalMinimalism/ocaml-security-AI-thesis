type prepared_file = { target : string; contents : string }
type prepared = { directories : string list; files : prepared_file list }
val prepare : manifest_path:string -> Model.t -> (string * string) list -> (prepared, string list) result
