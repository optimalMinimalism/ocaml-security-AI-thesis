# Timed runner

Requires OCaml 5.x, Dune 3.x, and the Unix library included with OCaml. The demo also uses `/bin/sleep` and `/bin/echo`.

Run `dune exec ./demo.exe`. The first job sleeps for two seconds, causing the second job to exceed its tolerance and be skipped; the third runs late. The log reports Unix timestamps in seconds. The recorded start time is sampled immediately after process creation returns, and lateness is measured at the preceding scheduling decision.
