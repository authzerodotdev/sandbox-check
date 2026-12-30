#!/bin/bash
set -euo pipefail
tenant=https://sandbox-check.authzero.dev
proxy=sandbox-proxy.authzero.dev:443

exchange() {
  printf %s "$PLATFORM_TOKEN" | curl --silent --show-error --fail-with-body "$tenant/oauth/token" \
    --data-urlencode "grant_type=urn:ietf:params:oauth:grant-type:token-exchange" \
    --data-urlencode "client_id=nightly-agent" \
    --data-urlencode "subject_token_type=urn:ietf:params:oauth:token-type:jwt" \
    --data-urlencode "subject_token@-" \
    --data-urlencode "resource=$tenant/sandbox-proxy" "$@"
}

failed=0
expect() {
  local what="$1" want="$2" got="$3"
  if [[ "$got" == *"$want"* ]]; then echo "ok    $what"; else echo "WRONG $what: want $want, got $got"; failed=1; fi
}

intent=$(jq --null-input --compact-output --arg proxy "$tenant/sandbox-proxy" \
  '{intent: {goal: "Check that a sandbox reaches the services it needs", target_resources: [$proxy]}}')
answer=$(exchange --data-urlencode "mission_intent=$intent")
proxy_token=$(jq --raw-output .access_token <<< "$answer")
echo "::add-mask::$proxy_token"
jq 'del(.access_token)' <<< "$answer"

export HTTPS_PROXY="https://sandbox:$proxy_token@$proxy"
export NO_PROXY=sandbox-check.authzero.dev

expect "a host of the list" 200 "$(curl --silent --output /dev/null --write-out '%{http_code}' https://example.com/)"
expect "a host of the list at another port" 200 "$(curl --silent --output /dev/null --write-out '%{http_code}' https://tls-v1-2.badssl.com:1012/)"
expect "the same host at port 443 is refused" "response 403" "$(curl --silent --show-error https://tls-v1-2.badssl.com/ 2>&1 || true)"
expect "a host that is not on the list is refused" "response 403" "$(curl --silent --show-error https://example.org/ 2>&1 || true)"
expect "a wrong token is refused" "response 407" "$(HTTPS_PROXY="https://sandbox:wrong@$proxy" curl --silent --show-error https://example.com/ 2>&1 || true)"

curl --silent --fail --header "Authorization: Bearer $proxy_token" "$tenant/sandboxes/authorities" > sandbox.pem
openssl x509 -in sandbox.pem -noout -subject -enddate
cat /etc/ssl/certs/ca-certificates.crt sandbox.pem > all.pem
export CURL_CA_BUNDLE="$PWD/all.pem" SSL_CERT_FILE="$PWD/all.pem"

echoed=$(curl --silent --show-error --fail-with-body https://postman-echo.com/get?check=1 || true)
expect "a route of Relay gets its key, and the sandbox does not see it" '***' "$echoed"
if [[ "$echoed" == *not-a-real-key* ]]; then echo "WRONG the sandbox sees the key"; failed=1; fi
expect "a method without a permission is refused" 403 "$(curl --silent --output /dev/null --write-out '%{http_code}' --request DELETE https://postman-echo.com/delete)"
export REQUESTS_CA_BUNDLE="$PWD/all.pem" NODE_EXTRA_CA_CERTS="$PWD/all.pem"
python3 -m venv venv && NO_PROXY=* venv/bin/pip install --quiet requests httpx
expect "python with requests" 200 "$(venv/bin/python -c 'import requests; print(requests.get("https://postman-echo.com/get").status_code)' 2>&1 | tail -1)"
expect "python with httpx" 200 "$(venv/bin/python -c 'import httpx; print(httpx.get("https://postman-echo.com/get").status_code)' 2>&1 | tail -1)"
echo "node $(node --version)"
expect "node with its own fetch" 200 "$(NODE_USE_ENV_PROXY=1 node -e 'fetch("https://postman-echo.com/get").then(r => console.log(r.status), e => console.log(String(e.cause || e)))' 2>&1 | tail -1)"
expect "gh, a program in Go" "Forbidden" "$(GH_TOKEN=none gh api --hostname example.org /user 2>&1 | tail -1)"
echo "python's own urllib: $(python3 -c 'import urllib.request; print(urllib.request.urlopen("https://postman-echo.com/get").status)' 2>&1 | tail -1)"

expect "a WebSocket through Relay" "said: hello" "$(python3 socket_check.py "$proxy_token" 2>&1 | tail -1)"
exit "$failed"
