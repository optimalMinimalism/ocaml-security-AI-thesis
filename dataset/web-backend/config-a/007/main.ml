let () =
  let store = Shipment_api.create_store () in
  Dream.run ~interface:"127.0.0.1" ~port:8080
  @@ Dream.router (Shipment_api.routes store)
