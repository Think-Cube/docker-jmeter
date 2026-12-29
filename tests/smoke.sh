#!/usr/bin/env bash
set -euo pipefail

image=${1:?usage: smoke.sh <image>}
here=$(cd "$(dirname "$0")" && pwd)
network=jmeter-smoke-$$
server=$network-server
controller=$network-controller

cleanup() {
  docker rm -f "$server" > /dev/null 2>&1 || true
  docker network rm "$network" > /dev/null 2>&1 || true
}
trap cleanup EXIT

run() {
  docker run --rm -i "$@"
}

# Successful samples in a CSV results file: the eighth column is "success".
successes() {
  awk -F, 'NR > 1 && $8 == "true"' | wc -l | tr -d ' '
}

test "$(run "$image" id -u < /dev/null)" != "0"

# Capture output first, so grep -q never cuts a docker run short under pipefail.
out=$(run "$image" < /dev/null)
grep -q 'The Apache Software Foundation' <<< "$out"
out=$(run "$image" java -version < /dev/null 2>&1)
grep -q 'version "21' <<< "$out"

# Non-GUI run: 2 users x 5 loops, with the HTML report, which needs the replaced FreeMarker.
out=$(run -v "$here:/plans:ro" "$image" sh -c \
  'jmeter -n -t /plans/smoke.jmx -l /tmp/results.jtl -j /tmp/jmeter.log -e -o /tmp/report > /dev/null &&
   test -s /tmp/report/index.html && test -s /tmp/report/content/js/dashboard.js && cat /tmp/results.jtl' < /dev/null)
test "$(successes <<< "$out")" = "10"

# Distributed run: a controller drives a jmeter-server over RMI with the image's fixed ports.
docker network create "$network" > /dev/null
docker run -d --name "$server" --network "$network" "$image" \
  jmeter-server -Djava.rmi.server.hostname="$server" > /dev/null
for _ in $(seq 60); do
  docker logs "$server" 2>&1 | grep -q 'Created remote object' && break
  sleep 1
done
if ! docker logs "$server" 2>&1 | grep -q 'Created remote object'; then
  docker logs "$server"
  exit 1
fi

out=$(run --name "$controller" --network "$network" -v "$here:/plans:ro" "$image" sh -c \
  "jmeter -n -t /plans/smoke.jmx -R $server -Djava.rmi.server.hostname=$controller -X \
     -l /tmp/results.jtl -j /tmp/jmeter.log > /dev/null && cat /tmp/results.jtl" < /dev/null)
test "$(successes <<< "$out")" = "10"
