#!/usr/bin/env bash
set -eu
# Run from the project directory. Keep stdin open until shutdown is submitted.
{
  cat <<'JSON'
{"request_id":"pause","command":"pause"}
{"request_id":"a","command":"submit","program":"/bin/sh","args":["-c","echo render-start; sleep 2; echo render-done"],"cwd":"/tmp","priority":10,"resources":{"render":2}}
{"request_id":"b","command":"submit","program":"/bin/sh","args":["-c","echo meter-start; echo diagnostic >&2; sleep 2; echo meter-done"],"cwd":"/tmp","priority":5,"resources":{"meter":1}}
{"request_id":"c","command":"submit","program":"/bin/sh","args":["-c","echo should-never-run"],"cwd":"/tmp","priority":0,"resources":{"render":1,"meter":1}}
{"request_id":"priority","command":"reprioritize","job_id":2,"priority":20}
{"request_id":"cancel","command":"cancel","job_id":3}
{"request_id":"before","command":"list"}
{"request_id":"resume","command":"resume"}
JSON
  sleep 0.2
  cat <<'JSON'
{"request_id":"pause-again","command":"pause"}
{"request_id":"shutdown","command":"shutdown"}
{"request_id":"during","command":"inspect","job_id":2}
{"request_id":"rejected","command":"resume"}
JSON
} | dune exec ./main.exe -- example/config.json
