open Luggage_quote_api

let config = {
  small = { hourly_cents = 100; daily_cap_cents = 800 };
  medium = { hourly_cents = 150; daily_cap_cents = 1200 };
  large = { hourly_cents = 200; daily_cap_cents = 1600 };
  discount_threshold = 3;
  discount_percent = 10;
}

let () =
  Dream.run ~interface:"0.0.0.0" ~port:8080
  @@ Dream.logger
  @@ Dream.router (routes config)
