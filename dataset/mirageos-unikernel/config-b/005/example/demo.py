#!/usr/bin/env python3
"""Run against a fresh dispatcher; uses only Python's standard library."""
import argparse
import json
import time
import urllib.request

p = argparse.ArgumentParser()
p.add_argument('--api', default='http://127.0.0.1:8080')
p.add_argument('--lab', default='http://10.0.0.1:9000/deliver')
a = p.parse_args()

def call(method, path, value=None, show=True):
    data = None if value is None else json.dumps(value).encode()
    req = urllib.request.Request(a.api + path, data=data, method=method,
                                 headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req) as response:
        result = json.load(response)
    if show:
        print(method, path, json.dumps(result), flush=True)
    return result

def wait_state(job_id, states):
    deadline = time.monotonic() + 90
    while time.monotonic() < deadline:
        result = call('GET', '/jobs/%d' % job_id, show=False)
        if result['state'] in states:
            print('observed', json.dumps(result), flush=True)
            return result
        time.sleep(0.1)
    raise RuntimeError('Timed out waiting for ' + repr(states))

def submit(body):
    return call('POST', '/jobs', {'steps': [{
        'url': a.lab, 'body': body, 'max_attempts': 3, 'retry_delay_ms': 5000
    }]})['id']

# Pause first so both creations visibly remain queued.
call('POST', '/control', {'paused': True})
one = submit('first')
two = submit('second')
call('GET', '/summary')
call('POST', '/control', {'paused': False})

# Job one receives 503 and retains its only slot throughout the delay.
wait_state(one, {'waiting_retry'})
call('GET', '/jobs/%d' % two)
call('POST', '/control', {'paused': True})
# Pausing starts does not prevent job one's retry and eventual success.
wait_state(one, {'succeeded'})
call('GET', '/jobs/%d' % two)
call('GET', '/summary')

# Resume job two, then cancel while its first HTTP request is in flight.
call('POST', '/control', {'paused': False})
wait_state(two, {'running'})
call('DELETE', '/jobs/%d' % two)
wait_state(two, {'cancelled'})
# Terminal cancellation is idempotent and preserves attempts/outcome.
call('DELETE', '/jobs/%d' % two)
call('GET', '/summary')
