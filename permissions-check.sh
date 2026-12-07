#!/usr/bin/env bash
set -euo pipefail

: "${VAULT_ADDR:?set VAULT_ADDR}"
: "${VAULT_TOKEN:?set VAULT_TOKEN}"
check=${1:?usage: $0 secret|acl}
name=${2:?usage: $0 $check <name>}
exit_code=0

DATA='{"data":{"value":"dummy"}}'
POL='{"policy":"path \"secret/data/x\" { capabilities = [\"read\"] }"}'
API="$VAULT_ADDR/v1"


code() {
    curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H "X-Vault-Token: $VAULT_TOKEN" "$@" || true;
}

probe() {
    local label=$1; shift
    local got; got=$(code "$@")

    case $got in
        2??) echo "ALLOWED $label ($got)" ;;
        403) echo "DENIED $label ($got)" ;;
        404) echo "NOT_FOUND $label ($got)" ;;
        *) echo "ERROR $label ($got)"; exit_code=1 ;;
    esac
}

case $check in
  secret)
    probe "read $name" "$API/secret/data/$name"
    probe "write $name" -X POST -d "$DATA" "$API/secret/data/$name" ;;
  acl)
    probe "list policies" -X LIST "$API/sys/policies/acl"
    probe "read policy $name" "$API/sys/policies/acl/$name"
    probe "write policy $name" -X POST -d "$POL" "$API/sys/policies/acl/$name"
    probe "delete policy $name" -X DELETE "$API/sys/policies/acl/$name" ;;
  *) echo "unknown check: $check"; exit 1 ;;
esac

exit $exit_code