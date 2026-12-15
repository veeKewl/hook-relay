# Private operator access

The public demo and machine publishing hosts provide no operator sign-in route. Connect to the dashboard through private HTTPS and authenticate with a named operator account. Workspace membership and the infrastructure diagnostics grant are separate permissions. Keep the host administrator identity separate from the restricted SSH identity used for forwarding.

## First workspace and operator

Run these commands from the approved deployment host, with the project-scoped `prod` function in the [production runbook](../../production/README.md#manual-release). Replace the sample actor and identifiers with the approved values for this change. Use the maintainer identifier that matches the host access record.

```sh
prod exec -e MAINTAINER_ID=release-maintainer -e NAME=Integration api \
  bin/rails operators:create_workspace

prod exec -e MAINTAINER_ID=release-maintainer -e EMAIL=operator@example.com \
  -e WORKSPACE_ID=WORKSPACE_UUID api bin/rails operators:provision
```

Provisioning reads and confirms the password without echo on the terminal. Use a unique password of at least 14 characters and at most 72 UTF-8 bytes. Do not put passwords into Compose arguments, command history, or environment variables. Send sign-in credentials through the approved private channel. Production workspace creation leaves the legacy API token unset.

If the deployment's retained database already has workspaces, grant the account access to the intended workspace ID instead of creating another workspace. The CLI emits the stable ID for a newly created workspace or operator. The IDs are safe to record in the release evidence. Credentials, sessions, CSRF tokens and private proxy keys stay out of evidence.

## Access changes and recovery

```sh
prod exec -e MAINTAINER_ID=release-maintainer -e OPERATOR_ID=OPERATOR_UUID \
  -e WORKSPACE_ID=WORKSPACE_UUID api bin/rails operators:grant_workspace

prod exec -e MAINTAINER_ID=release-maintainer -e OPERATOR_ID=OPERATOR_UUID \
  -e WORKSPACE_ID=WORKSPACE_UUID api bin/rails operators:revoke_workspace

prod exec -e MAINTAINER_ID=release-maintainer -e OPERATOR_ID=OPERATOR_UUID \
  -e GRANTED=1 api bin/rails operators:operations_grant

prod exec -e MAINTAINER_ID=release-maintainer -e OPERATOR_ID=OPERATOR_UUID \
  -e GRANTED=0 api bin/rails operators:operations_grant

prod exec -e MAINTAINER_ID=release-maintainer -e OPERATOR_ID=OPERATOR_UUID \
  api bin/rails operators:reset_password

prod exec -e MAINTAINER_ID=release-maintainer -e OPERATOR_ID=OPERATOR_UUID \
  api bin/rails operators:disable
```

Authorization reads the live account and membership on each management request. Revoking a membership denies the next request for that workspace. The diagnostics grant changes on the next readiness request. Disabling an account and resetting its password revoke its current sessions. Disabling is intended for offboarding. Use a password reset to recover an active account. Remove any compromised host forwarding keys separately. Restore procedures run `operators:invalidate_sessions` with `MAINTAINER_ID` before serving restored operator traffic.

## Private HTTPS and browser access

Ask a deployment maintainer for authorized access to the private listener and the Caddy CA fingerprint through trusted channels. Verify the fingerprint, then trust the CA's public certificate using a dedicated profile or scoped trust store. Keep private key material on the deployment host. Forward loopback using the verified SSH host identity.

```sh
ssh -N -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:18443:127.0.0.1:18443 operator-ssh-user@approved-ssh-host
```

Open `https://127.0.0.1:18443`. The certificate includes the IP literal and must validate normally. The browser signs in at the private origin and uses a host-only session cookie. Sessions expire after 30 minutes idle or eight hours total. Sensitive requests require an authenticity token, and a workspace selection is required if the account has multiple memberships.

To validate revocation in an isolated rehearsal, sign in as two operators with separate browser contexts, revoke one membership, and retry the requests. Verify the revoked workspace action is denied and the other session stays scoped. Use a signed-in ordinary operator to verify private readiness detail returns 403, then grant and revoke the role and repeat. Check the attributable audit record without retaining credentials in the evidence.
