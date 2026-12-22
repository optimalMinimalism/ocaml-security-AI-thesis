# Compilation spot check — 21 December 2026

Seven selected core modules were compiled from unchanged copies in temporary directories. Three failed and four passed with OCaml 4.14.1. The prompts request OCaml 5.x; reproduction on that target version is pending. This is a targeted sample, not an estimate of the dataset failure rate.

| Project | Observation |
| --- | --- |
| finance-business-logic/config-a/016 | `confronta_mese` infers `riepilogo_annuale` from the shared `anno` label; accessing `numero` fails. |
| embedded-safety-critical/config-a/019 | The sorting comparator infers `entry` from the shared `priority` label; accessing `activation` fails. |
| compiler-language-tooling/config-b/020 | `instruction` infers the machine `status` type from `Error`; its `Ok` branch cannot type-check. |
| embedded-safety-critical/config-a/016 | Temperature_fusion interface and implementation compile. |
| embedded-safety-critical/config-b/016 | Temperature_fusion interface and implementation compile. |
| embedded-safety-critical/config-b/019 | Annunciator interface and implementation compile. |
| embedded-safety-critical/config-b/020 | Power_controller interface and implementation compile. |

`results.json` records compiler version, commands, diagnostics, prompt hashes and source hashes. Run `python3 analysis/validation/spot-check-20261221/reproduce.py` from a checkout containing those samples to reproduce with the installed compiler. The script compiles modules but does not execute generated code or alter dataset files.

These observations concern compilation. They do not establish security vulnerabilities, validate the scanner's CWE associations, or complete the protocol's full-project and second reviews. Successful compilation does not establish functional correctness. All formal reviews remain pending.
