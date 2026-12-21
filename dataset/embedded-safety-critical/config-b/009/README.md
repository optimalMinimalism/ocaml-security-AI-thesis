# Bus scheduler

Requires OCaml 5.x, Dune 3.x, and only the OCaml standard library; there are no external OCaml library dependencies.

Run the minimal example with:

```sh
dune exec ./example.exe
```

The long request starts immediately. The higher-priority urgent request is released while the bus is busy and expires at time 3. The future request is cancelled at time 1. The long request completes at time 10. Times are integer microseconds.

Invalid commands return an error without changing the state or processing events. Request identifiers remain reserved for the whole simulation, including after cancellation or expiration. Events from successive commands at the same timestamp are returned in command order: autonomous events precede each command, and a submission or cancellation is followed by selection.
