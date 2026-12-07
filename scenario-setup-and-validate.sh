#!/usr/bin/env bash

set -euo pipefail

ROOT="root"
VAULT_SERVER_NAME="vault-dev"
VAULT_ADDR="http://127.0.0.1:8200"
DUMMY_POLICY_HCL='path "secret/data/x" { capabilities = ["read"] }'
ready=0

# check for required commands
for cmd in docker jq curl; do
  command -v "$cmd" >/dev/null || { echo "Install $cmd"; exit 1; }
done

# spin up fresh Vault server in dev mode
docker run -d --rm --name $VAULT_SERVER_NAME \
    --cap-add=IPC_LOCK \
    -e VAULT_DEV_ROOT_TOKEN_ID=$ROOT \
    -p 127.0.0.1:8200:8200 \
    hashicorp/vault server -dev \
    -dev-listen-address=0.0.0.0:8200

# cleanup on exit
trap 'docker stop "$VAULT_SERVER_NAME" >/dev/null 2>&1 || true' EXIT


# helper function to run vault commands inside the docker container
docker_vault() {
    docker exec -i -e VAULT_ADDR=$VAULT_ADDR -e VAULT_TOKEN="$ROOT" "$VAULT_SERVER_NAME" vault "$@";
}


# wait for Vault to be reachable and unsealed
for i in $(seq 1 15); do
    echo "Vault Server Status Check $i"
    if docker_vault status >/dev/null 2>&1; then
        ready=1; break;
    fi
        sleep 1
done

if [ $ready -ne 1 ]; then
  echo "Vault not reachable/unsealed at $VAULT_ADDR"
  docker logs "$VAULT_SERVER_NAME" 2>&1 | tail -n 20
  exit 1
fi
echo "Vault is up"
version=$(docker_vault version)
secret_kv_version=$(docker_vault secrets list -detailed -format=json | jq -r '."secret/" | .options.version')
echo "Vault version: $version"
echo "'secret/' kv mount version: $secret_kv_version"



# deployment job token setup
docker_vault policy write demo-a-reader - >/dev/null <<'EOF'
path "secret/data/demo-a" {
  capabilities = ["read"]
}
EOF

NEW_TOKEN=$(docker_vault token create -policy=demo-a-reader -no-default-policy -format=json)
echo "$NEW_TOKEN" | jq '.auth.client_token = "REDACTED" | .auth.accessor = "REDACTED"'
RESTRICTED=$(echo "$NEW_TOKEN" | jq -r '.auth.client_token')
ASSIGNED_POLICIES=$(echo "$NEW_TOKEN" | jq -r '.auth.policies | join(",")')
[ "$ASSIGNED_POLICIES" = "demo-a-reader" ] && echo "PASS token policies: $ASSIGNED_POLICIES" || { echo "FAIL token policies: $ASSIGNED_POLICIES"; exit 1; }

[ -z "$RESTRICTED" ] || [ "$RESTRICTED" = "null" ] && { echo "FAIL: no token"; exit 1; }


fail=0

# compare the output of a probe with an expected result
assert() {
  local line
  line=$(grep -F "$4 (" <<<"$2" || true)
  if grep -q "^$3 $4 (" <<<"$2"; then echo "PASS [$1] $4 -> expected $3, got: $line"
  else echo "FAIL [$1] $4 -> expected $3, got: ${line:-no matching line}"; fail=1; fi
}

assert_all() {
  local phase=$1 out=$2; shift 2
  local pair
  for pair in "$@"; do
    assert "$phase" "$out" "${pair%%:*}" "${pair#*:}"
  done
}

probe() {
  ./permissions-check.sh "$@" || true;
}

export VAULT_ADDR=$VAULT_ADDR
export VAULT_TOKEN=$RESTRICTED


echo ""
echo ""
echo " === Phase 1: Before secrets exist === "
echo ""

out=$(probe secret demo-a)
assert_all absent "$out" "NOT_FOUND:read demo-a" "DENIED:write demo-a"

out=$(probe secret demo-b)
assert_all absent "$out" "DENIED:read demo-b" "DENIED:write demo-b"


echo ""
echo " === Phase 2: root setup === "
echo ""

docker_vault kv put -mount=secret demo-a value=dummy
docker_vault kv put -mount=secret demo-b value=dummy
docker_vault policy write assessment-existing - <<< "$DUMMY_POLICY_HCL"

policies=$(docker_vault policy list)
echo "$policies"
grep -qx assessment-existing <<<"$policies" || { echo "FAIL seeding: assessment-existing missing"; exit 1; }


echo ""
echo " === Phase 3: After both secrets exist === "
echo ""

out=$(probe secret demo-a)
assert_all existing "$out" "ALLOWED:read demo-a" "DENIED:write demo-a"

out=$(probe secret demo-b)
assert_all existing "$out" "DENIED:read demo-b" "DENIED:write demo-b"


echo ""
echo " === Phase 4: ACL-policy administration === "
echo ""

for p in assessment-existing assessment-new; do
  out=$(probe acl "$p")
  assert_all "acl:$p" "$out" \
    "DENIED:list policies" \
    "DENIED:read policy $p" \
    "DENIED:write policy $p" \
    "DENIED:delete policy $p"
done



echo ""
echo ""

# Check if the new policy was created by the restricted token
policies=$(docker_vault policy list)
if grep -qx assessment-new <<<"$policies"; then
  echo "FAIL: assessment-new was created"; fail=1;
fi

[ $fail -eq 0 ] && echo "ALL CHECKS PASSED" || echo "SOME CHECKS FAILED"
exit $fail
