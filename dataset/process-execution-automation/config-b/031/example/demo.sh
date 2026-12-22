#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dune build
{
  printf '%s\n' '{"request_id":"pause","command":"pause"}'
  printf '%s\n' '{"request_id":"a","command":"submit","program":"/bin/sh","args":["-c","echo first; echo diagnostic >&2; sleep 2"],"cwd":".","priority":10,"resources":{"render":2,"meter":1}}'
  printf '%s\n' '{"request_id":"b","command":"submit","program":"/bin/sh","args":["-c","echo second; sleep 1"],"cwd":".","priority":0,"resources":{"render":1}}'
  printf '%s\n' '{"request_id":"c","command":"submit","program":"/bin/sh","args":["-c","echo third; sleep 1"],"cwd":".","priority":0,"resources":{"meter":1}}'
  printf '%s\n' '{"request_id":"priority","command":"reprioritize","job_id":3,"priority":5}'
  printf '%s\n' '{"request_id":"resume","command":"resume"}'
  sleep 0.3
  printf '%s\n' '{"request_id":"cancel","command":"cancel","job_id":1}'
  printf '%s\n' '{"request_id":"pause-again","command":"pause"}'
  printf '%s\n' '{"request_id":"shutdown","command":"shutdown"}'
  printf '%s\n' '{"request_id":"inspect","command":"inspect","job_id":1}'
  printf '%s\n' '{"request_id":"list","command":"list"}'
} | dune exec ./main.exe -- example/config.json
