#!/usr/bin/env python3
"""Eseguire con l'API appena avviata e il laboratorio attivo."""
import json
import time
import urllib.request

API = 'http://127.0.0.1:8080'

def call(method, path, value=None, verbose=True):
    data = None if value is None else json.dumps(value).encode()
    req = urllib.request.Request(API + path, data=data, method=method,
                                 headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req) as response:
        result = json.load(response)
        if verbose:
            print(method, path, response.status, json.dumps(result))
        return result

def step(path, delay=3000):
    return {'url': 'http://127.0.0.1:9000' + path, 'body': 'sample',
            'max_attempts': 2, 'retry_delay_ms': delay}

def wait_state(job_id, state, timeout=15):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        result = call('GET', f'/jobs/{job_id}', verbose=False)
        if result['state'] == state:
            print('Observed', json.dumps(result))
            return result
        time.sleep(0.02)
    raise RuntimeError(f'Job {job_id} did not reach {state}')

# Entrambi i POST restituiscono queued; K=1 lascia il secondo in coda.
first = call('POST', '/jobs', {'steps': [step('/first')]})['id']
second = call('POST', '/jobs', {'steps': [step('/second')]})['id']
wait_state(first, 'waiting_retry')  # primo esito 503, attempts=1
call('POST', '/control', {'paused': True})
wait_state(first, 'succeeded')      # il retry continua durante la pausa: 200
wait_state(second, 'queued')       # la pausa impedisce questo avvio
call('DELETE', f'/jobs/{second}')  # cancelled, current_step=null
call('POST', '/control', {'paused': False})

# Annullamento durante waiting_retry: libera immediatamente lo slot.
third = call('POST', '/jobs', {'steps': [step('/third', 10000)]})['id']
wait_state(third, 'waiting_retry')
call('DELETE', f'/jobs/{third}')

# Annullamento durante HTTP: rimane running fino alla risposta del laboratorio.
fourth = call('POST', '/jobs', {'steps': [step('/slow-fourth')]})['id']
wait_state(fourth, 'running')
call('DELETE', f'/jobs/{fourth}')
wait_state(fourth, 'cancelled')
call('GET', '/summary')
# Finale: succeeded=1, cancelled=3, altri stati=0, active=0, paused=false.
