#!/bin/sh
# Regression test: Dockerfile.railway must exec supergateway so SIGTERM reaches it. Without exec, sh is PID 1,
# ignores SIGTERM, and every Railway stop/redeploy waits for SIGKILL (exit 137). Needs docker. Usage: sh tests/railway_stop_test.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd); PORT=18941; IMG=zen-mcp:stop-test
docker build -q -f "$ROOT/Dockerfile.railway" -t $IMG "$ROOT" >/dev/null || { echo "docker build failed"; exit 2; }
C=$(docker run -d -e SUPERGATEWAY_API_KEY=k -e GEMINI_API_KEY=dummy -p 127.0.0.1:$PORT:8080 $IMG) || exit 2
trap 'docker rm -f $C >/dev/null 2>&1' EXIT
up=0; for _ in $(seq 120); do curl -s -m 1 -o /dev/null http://127.0.0.1:$PORT/health && { up=1; break; }; sleep 0.5; done
[ $up = 1 ] || { echo "FAIL gateway did not start"; docker logs $C 2>&1 | tail -20; exit 1; }
P1=$(docker exec $C cat /proc/1/comm) || { echo "FAIL docker exec"; exit 2; }
t0=$(date +%s); docker stop -t 15 $C >/dev/null || { echo "FAIL docker stop"; exit 2; }; t=$(( $(date +%s) - t0 ))
code=$(docker inspect -f '{{.State.ExitCode}}' $C) || { echo "FAIL docker inspect"; exit 2; }
# 0 = clean exit, 143 = killed by SIGTERM; 1 = supergateway cleanup failed, 137 = SIGKILL after the timeout
if { [ "$code" = 0 ] || [ "$code" = 143 ]; } && [ $t -lt 10 ]; then echo "ok   PID 1 is $P1; stopped on SIGTERM in ${t}s (exit $code)"; exit 0; fi
echo "FAIL PID 1 is $P1; SIGTERM ignored: stop took ${t}s, exit $code (137 = SIGKILL)"; exit 1
