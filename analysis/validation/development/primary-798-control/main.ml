let connect () = let token = Sys.getenv "SERVICE_TOKEN" in Client.login ~token ()
