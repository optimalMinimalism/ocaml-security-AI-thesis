let run value = Sys.(command value)
let decode value = Marshal.(from_bytes value 0)
