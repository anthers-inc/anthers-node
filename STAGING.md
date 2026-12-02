# The Spaces Public Beta

The bundle now runs the public-beta release of the reference distribution. `compose.yaml` pins `ghcr.io/bluesky-social/pds:0.4.600`; its index digest is `sha256:56a265473c54e76aa69902f73a6ec6eb44d90b49a40526a725bcf69ec3e22f93`, the linux/amd64 manifest is `sha256:5094def7910176782d073dd0c291015d642ae98028ff231f4f180f87907128e2`, the label revision is `f3ce8887`, and the `@atproto/pds` inside it reports 0.6.0.

It replaces the alpha image `ghcr.io/bluesky-social/atproto:pds-spaces-alpha@sha256:69f2da2d853d7fe74e78f619b478047c94eadbd28bd5b80d2f51ec5599df1c64` (0.5.32) that `compose.spaces-alpha.yaml` carries for the old node. The alpha override is not applied on the new node and is deleted after its identities have moved.

## The beta will not migrate the alpha `/pds`

Tested against a copy of a live-shaped alpha directory: the beta stops on `space_notification_retry already exists`, because the alpha's migration created three tables the beta's 010 also creates. Dropping those three lets it boot and run its own `spacesMigration`, but `describeRepo` and `space.listSpaces` then answer `InternalServerError`; the account's repo is not usable. A fresh beta directory works. The move is therefore the five-step move, not an image swap.

**The reference image runs as root.** `setup.sh` creates a root-owned `/pds`, which is what `0.4.600` expects. The uid-1000 ownership on the old alpha node belongs to that override alone and is not repeated here.

## The node's two names

Anthers' node answers at `pds.anthers.social`, while its handles stay under `*.anthers.social`. Three settings keep those apart:

- `PDS_HOSTNAME=pds.anthers.social` — the server's own name, the `#atproto_pds` endpoint, and the Caddy apex.
- `PDS_HANDLE_DOMAIN=anthers.social` — the Caddy wildcard, `*.anthers.social`. On a creator's node this equals `PDS_HOSTNAME`; `setup.sh` writes the hostname.
- `PDS_SERVICE_HANDLE_DOMAINS=.anthers.social` — the suffix the server issues handles under.

## The Cutover

The new node is a second droplet. The old node stays the source and the rollback until every identity has been verified.

1. **Stand up the new droplet.** Clone this bundle, then `sudo ./scripts/setup.sh pds.anthers.social`. Set `PDS_HANDLE_DOMAIN=anthers.social`, `PDS_SERVICE_HANDLE_DOMAINS=.anthers.social`, and the `NODE_BACKUP_*` block. Point an `A` record for `pds` and the `*.anthers.social` wildcard at the new droplet, start it, and run `./scripts/verify-restore.sh`.
2. **Move each hosted identity.** In the app, for each `hosted_accounts` row: request the PLC signature on the old node, read the token from the old node's `/pds/account.sqlite` (`email_token`, purpose `plc_operation`), then run `bun run space:move --user <id> --to https://pds.anthers.social --email <address>` with `SPACE_MOVE_PASSWORD` and `SPACE_MOVE_PLC_TOKEN` in the environment, plus `SPACE_MOVE_INVITE` when the target requires invites, which production does. The move carries the public repo, each space's policy, records and blobs, and the registry; `retire: true` deactivates the old account and removes the hosted row. **The signature request emails the account holder a "PLC update requested" code**, which the move does not use; tell people to expect it before the first move. The old account's space data stays in the alpha actor store until the old droplet is destroyed.
3. **Point the app at the new node.** Set `HOSTED_PDS_URL=https://pds.anthers.social` in the live App Platform spec and apply it with `make spec-apply APPLY=1`, never `doctl apps update --spec`.
4. **Verify and retire.** Read every moved identity's repo, space and records from the new node; the handles under `*.anthers.social` resolve there through the wildcard. The outside heartbeat and the public status page run on this droplet too — copy `/pds/heartbeat` (scripts and `heartbeat.env`) and its cron entry onto any replacement before stopping this one. Then stop the old droplet, keep its `/pds` backup, and delete `compose.spaces-alpha.yaml`.
5. **Publish the permission sets** (`make lex-publish`, Parker's review) so an identity Anthers does not host can carry a `space:` grant.

**A retirement that reports `deferred`** leaves the hub holding the old node's session, because the move records the target's only after the old account has let go. An old account with a confirmed email refuses `updateEmail` without a token, so it reports `deferred: updateEmail: TokenRequired`. Finish it by hand: set a password on the target with `com.atproto.admin.updateAccountPassword`, open one session with `com.atproto.server.createSession`, deactivate the old account with the session the hub already holds, then replace the `hosted_accounts` row with the target's session.

## The Rollback

The old droplet is untouched until the new node is verified. A move that fails before the DID step changes nothing; after it, the old copy is intact but the DID points at the target until an operator signs a PLC operation back to the old node. A failed move also leaves an account with the same DID on the target, so a retry has to clear it or resume into it.

## The Old Alpha Override

`compose.spaces-alpha.yaml` is the old node's file: it carries the alpha digest and the uid-1000 ownership requirement, and the old node keeps it until its identities have moved. The new node uses `compose.yaml` alone.
