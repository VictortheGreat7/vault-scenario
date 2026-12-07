# Least-privilege Vault policy for a deployment job scenario

For a scenario where a deployment job needs to read one application's credentials (`secret/demo-a`) from HashiCorp Vault and nothing else, `scenario-setup-and-validate.sh` starts a disposable dev server, installs a corrected policy, creates the restricted token, seeds test data, and asserts every expected result using a reusable probe script, `permissions-check.sh` that reports what any token can do against a secret or ACL-policy name (uses `VAULT_ADDR` and `VAULT_TOKEN`).

## The corrected policy

```hcl
path "secret/data/demo-a" {
  capabilities = ["read"]
}
```

### Decisions on Policy Attributes

- Only `demo-a` is covered, so `demo-b` and every other secret are denied by default.
- The job consumes/reads a credential. It doesn't need to create, update, delete, or list.
- `secret/` is a KV v2 mount. `vault kv get -mount=secret demo-a` is shorthand for a request to `/v1/secret/data/demo-a`, and policies match the real API path. A policy on `secret/demo-a` would match nothing.
- Token created with `-no-default-policy`, so the `default` policy does not add anything and the token carries only `demo-a-reader`.

## What was wrong with the original policy

```hcl
path "secret/data/*" {
  capabilities = ["read", "update"]
}
```

It is too broad. Especially if it is a production vault server.
When there are existing secrets, `read` lets the token read every one of them under `secret/data/` (`demo-b` and any other credentials stored there), and `update` lets it overwrite any of them. When there are no secrets stored, since the policy does not grant `create`, the token is not permitted to create new ones.
The job only needs to read one secret, so both the wildcard (`*`) and `update` are excess.

## Running the check

Requirements: `docker`, `jq`, `curl`, port 8200 free on 127.0.0.1.
With both `scenario-setup-and-validate.sh` and `permissions-check.sh` in the same working directory, run:

```bash
chmod +x scenario-setup-and-validate.sh permissions-check.sh
./scenario-setup-and-validate.sh
```

The script:

1. Starts a fresh `hashicorp/vault` dev server (in-memory, root token `root`).
2. Using root: installs `demo-a-reader` and creates the token with `vault token create -policy=demo-a-reader -no-default-policy`, then checks that the assigned policies are only `demo-a-reader`.
3. Using the restricted token: checks both secrets while absent.
4. Using root: creates `demo-a`, `demo-b` (dummy values) and the disposable ACL policy `assessment-existing`.
5. Using the restricted token: checks secret read, update, and ACL administration limits.
6. Stops and cleans up the server.

Root is used only for setup and seeding. Every permission check uses the restricted token, passed explicitly through `VAULT_TOKEN`.

### Expected results

| Phase | Request (restricted token) | Expected |
| --- | --- | --- |
| Absent | write (create) `demo-a`, write (create) `demo-b` | Denied (403) |
| Absent | read `demo-a` | 404 (authorized, secret missing) |
| Existing | read `demo-a` | Allowed (200) |
| Existing | read `demo-b` | Denied (403) |
| Existing | write (update) `demo-a`, write (update) `demo-b` | Denied (403) |
| ACL | list policies | Denied (403) |
| ACL | read / write (update) / delete `assessment-existing` | Denied (403) |
| ACL | create `assessment-new` | Denied (403) |

A denial counts only if the response is an authorization failure (HTTP 403).
A 400, an unexpected 404, or a connection failure fails the check.

### Using the probe on another token

```bash
export VAULT_ADDR=http://127.0.0.1:8200
export VAULT_TOKEN=<token to test>
./permissions-check.sh secret demo-a
./permissions-check.sh acl assessment-existing
```

It prints `ALLOWED`, `DENIED`, `NOT_FOUND`, or `ERROR` per request. It does not judge the results. The scenario script does that. **The probe sends real writes and deletes**, so a permissive token will overwrite secrets and delete policies. Use only against a disposable server to avoid unintentional data or policy tampering.

## Environment

- Vault: v2.2.2
- `secret/`: KV v2 (`map[version:2]`)
- Docker: 29.10.1
- jq: 1.8.1
- curl: 8.18.0

## Evidence

A sample output of one full run can be found in [output.md](./output.md). The token and accessor are redacted. Only policy names appear for the token. Secret values are dummy data.

## Disposable Environment Limitations

- Data is cleared when the server stops. So debugging is limited to what you can add to the scenario script.
- Vault records no log of the denied requests, so the evidence is the script's own output and not Vault's audit trail.
