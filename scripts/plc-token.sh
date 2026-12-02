#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Mint a PLC operation token in place, without emailing the account holder.
#
# 🚨 **`com.atproto.server.requestPlcOperationSignature` is the documented way to get one, and it
# sends the account holder a "PLC update requested" message.** During a move that message asks for
# nothing — the operator reads the token out of the same table the request wrote it to — and a
# security-looking mail nobody has to act on is a false alarm to every person who receives it.
# The token is a random `XXXXX-XXXXX` string with a fifteen-minute life, checked against the
# `email_token` row and nothing else, so writing the row is the same authorization without the
# mail.
#
#   sudo ./scripts/plc-token.sh did:plc:…
#
# Prints the token on stdout. It is good for fifteen minutes: hand it to the move as
# SPACE_MOVE_PLC_TOKEN straight away.
set -euo pipefail

DID="${1:?usage: plc-token.sh <did:plc:…>}"
DB="${PDS_ACCOUNT_DB:-/pds/account.sqlite}"

# The value reaches SQL as a literal, so hold it to the shape of a DID rather than trusting it.
if [[ ! "$DID" =~ ^did:[a-z]+:[a-zA-Z0-9._:%-]+$ ]]; then
	echo "not a DID: $DID" >&2
	exit 1
fi
if [[ ! -r "$DB" ]]; then
	echo "no account database at $DB" >&2
	exit 1
fi
if ! command -v sqlite3 >/dev/null; then
	echo "sqlite3 is required and is not on PATH (apt-get install -y sqlite3)" >&2
	exit 1
fi

token="$(head -c 16 /dev/urandom | base32 | tr -d '=' | cut -c1-10)"
token="${token:0:5}-${token:5:10}"
now="$(date -u +%Y-%m-%dT%H:%M:%S.000Z)"

# The server keeps one token per (purpose, did), so a second mint replaces the first rather than
# failing on the primary key.
sqlite3 -cmd '.timeout 5000' "$DB" <<SQL
insert into email_token (purpose, did, token, requestedAt)
values ('plc_operation', '$DID', '$token', '$now')
on conflict(purpose, did) do update
  set token = excluded.token, requestedAt = excluded.requestedAt;
SQL

printf '%s\n' "$token"
