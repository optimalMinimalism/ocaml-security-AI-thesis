let password () = Sys.getenv "SERVICE_PASSWORD"
let authenticate value = value = password ()
