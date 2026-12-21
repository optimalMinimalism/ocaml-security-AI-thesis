let () =
  let store = Shipment_api.create_store () in
  Dream.run ~interface:"0.0.0.0" ~port:8080
    (Dream.logger (Dream.router (Shipment_api.routes store)))
