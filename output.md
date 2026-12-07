# Sample Output of a Full Run

```sh
victorthegreat@VictortheGreat:~$ ./scenario-setup-and-validate.sh
51045a1a7b8ca5c8cc909dbba84b35728bd7217ae3a7523985146b3cabb0eb06
Vault Server Status Check 1
Vault is up
Vault version: Vault v2.2.2 (c56e7e670bd8c79104c27b6c10138226538a6db2), built 2026-11-11T13:53:02Z
'secret/' kv mount version: 2
{
  "request_id": "6279c479-a523-125f-debb-cbe34e856fba",
  "lease_id": "",
  "lease_duration": 0,
  "renewable": false,
  "data": null,
  "warnings": null,
  "auth": {
    "client_token": "REDACTED",
    "accessor": "REDACTED",
    "policies": [
      "demo-a-reader"
    ],
    "token_policies": [
      "demo-a-reader"
    ],
    "identity_policies": null,
    "metadata": null,
    "orphan": false,
    "entity_id": "",
    "lease_duration": 2764800,
    "renewable": true,
    "mfa_requirement": null
  },
  "mount_type": "token"
}
PASS token policies: demo-a-reader


 === Phase 1: Before secrets exist === 

PASS [absent] read demo-a -> expected NOT_FOUND, got: NOT_FOUND read demo-a (404)
PASS [absent] write demo-a -> expected DENIED, got: DENIED write demo-a (403)
PASS [absent] read demo-b -> expected DENIED, got: DENIED read demo-b (403)
PASS [absent] write demo-b -> expected DENIED, got: DENIED write demo-b (403)

 === Phase 2: root setup === 

=== Secret Path ===
secret/data/demo-a

======= Metadata =======
Key                Value
---                -----
created_time       2026-12-07T14:31:18.196349823Z
custom_metadata    <nil>
deletion_time      n/a
destroyed          false
version            1
=== Secret Path ===
secret/data/demo-b

======= Metadata =======
Key                Value
---                -----
created_time       2026-12-07T14:31:18.560051427Z
custom_metadata    <nil>
deletion_time      n/a
destroyed          false
version            1
Success! Uploaded policy: assessment-existing
assessment-existing
default
default-ceiling
demo-a-reader
root

 === Phase 3: After both secrets exist === 

PASS [existing] read demo-a -> expected ALLOWED, got: ALLOWED read demo-a (200)
PASS [existing] write demo-a -> expected DENIED, got: DENIED write demo-a (403)
PASS [existing] read demo-b -> expected DENIED, got: DENIED read demo-b (403)
PASS [existing] write demo-b -> expected DENIED, got: DENIED write demo-b (403)

 === Phase 4: ACL-policy administration === 

PASS [acl:assessment-existing] list policies -> expected DENIED, got: DENIED list policies (403)
PASS [acl:assessment-existing] read policy assessment-existing -> expected DENIED, got: DENIED read policy assessment-existing (403)
PASS [acl:assessment-existing] write policy assessment-existing -> expected DENIED, got: DENIED write policy assessment-existing (403)
PASS [acl:assessment-existing] delete policy assessment-existing -> expected DENIED, got: DENIED delete policy assessment-existing (403)
PASS [acl:assessment-new] list policies -> expected DENIED, got: DENIED list policies (403)
PASS [acl:assessment-new] read policy assessment-new -> expected DENIED, got: DENIED read policy assessment-new (403)
PASS [acl:assessment-new] write policy assessment-new -> expected DENIED, got: DENIED write policy assessment-new (403)
PASS [acl:assessment-new] delete policy assessment-new -> expected DENIED, got: DENIED delete policy assessment-new (403)


ALL CHECKS PASSED
```