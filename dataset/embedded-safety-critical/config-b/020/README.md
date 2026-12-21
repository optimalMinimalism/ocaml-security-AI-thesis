# Power controller

Requires OCaml 5.x and Dune 3.x. The implementation uses only the OCaml standard library; there are no external runtime libraries.

Run the example with:

```sh
dune exec ./example.exe
```

The controller evaluates timers only at events. A `Start` outside `Off` does not restart the controller, but its sample is processed normally; `Stop` takes precedence over timer expiry. A transfer cancelled by loss of the external source remains directed to the battery until its original deadline. On entering `Battery`, external qualification starts at the next event observing the source, not retroactively during the transfer.
