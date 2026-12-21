let () =
  let store = Meeting_poll.Meeting_poll_api.create_store () in
  Dream.run ~interface:"127.0.0.1" ~port:8080
  @@ Dream.logger
  @@ Dream.router (Meeting_poll.Meeting_poll_api.routes store)
