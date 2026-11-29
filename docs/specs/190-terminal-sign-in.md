# Sign-in for the terminal and vcs

The rest of sign-in, for
[#190](https://github.com/nca-apprentices/jjforge/issues/190): `jf login`,
vcs checking tokens, the device sign-in that `jf login` uses, and signed
operations. It
builds on the sign-in of the web app in [Human login](6-human-login.md),
whose sessions, tokens, and device sign-in it reuses. It follows
[ADR 0002](../adr/0002-state-boundaries-and-tokens.md) and
[ADR 0007](../adr/0007-one-identity-for-access-and-signatures.md).

## Requirements

Each issue states its requirement and lists its functional requirements,
each with an ID such as 164.2, which its scenario names.

- [#12](https://github.com/nca-apprentices/jjforge/issues/12) Repository reads
  keep working while sign-in is down. Flow: [a request to
  vcs](#a-request-to-vcs). Scenario:
  [12-reads-without-sign-in.bats](../../e2e/cli/12-reads-without-sign-in.bats).
- [#9](https://github.com/nca-apprentices/jjforge/issues/9) Sign in on a machine
  without a browser. Flow: [sign in with a device
  code](#sign-in-with-a-device-code). Scenario:
  [9-device-sign-in.hurl](../../e2e/http/9-device-sign-in.hurl).
- [#161](https://github.com/nca-apprentices/jjforge/issues/161) Push and clone
  for a working day after one sign-in. Flow: [`jf login`](#jf-login), [device
  sign-in](#sign-in-with-a-device-code), [refresh](6-human-login.md#refresh).
  Scenario:
  [161-terminal-working-day.bats](../../e2e/cli/161-terminal-working-day.bats).
- [#163](https://github.com/nca-apprentices/jjforge/issues/163) Each operation
  carries the forge's signature. Flow: [sign an operation](#sign-an-operation).
  Scenario:
  [163-operation-signature.bats](../../e2e/cli/163-operation-signature.bats).
- [#164](https://github.com/nca-apprentices/jjforge/issues/164) A request
  reaches a repository only with proof of its principal. Flow: [a request to
  vcs](#a-request-to-vcs). Scenario:
  [164-proof-of-principal.bats](../../e2e/cli/164-proof-of-principal.bats).

## Flow

### `jf login`

`jf login` is the client `jf` of the
[device sign-in](#sign-in-with-a-device-code). It opens the
browser at `verification_uri_complete` when it runs in a terminal, polls,
and saves the tokens. Before a request, it renews a token that expires
within 30 seconds, as [refresh](6-human-login.md#refresh) gives, under a
lock on its credentials file.

### Sign in with a device code

A program without a browser, such as `jf login`, asks for a device code
and shows the user code, such as `WDJB-MJHT`, as `gh auth login` does. The
person opens `/device` in the web app, signs in there, sees which client
asks for what, and presses Approve. The user code is short, for the person.
The device code is long and secret, and only the program holds it.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> pending: a program asks for a device code
    pending --> approved: Approve
    pending --> denied: Deny
    pending --> expired: 15 minutes pass
    approved --> redeemed: the program swaps the device code
```

1. Start: the client is `jf`, and `org` has a connection. Refused:
   `invalid_client` or `invalid_request`. Store the hash of a new device
   code and a new user code for 15 minutes.
2. Show: `GET /api/v1/me/device-authorizations/{code}` checks the token as
   [a request to the server](6-human-login.md#a-request-to-the-server) does, and finds a
   pending device sign-in of an organization the person belongs to.
   Refused: 404 `not_found`.
3. Decide: one update moves it from pending to approved, for the person, or
   to denied. Refused: 404 `not_found` when nothing pending matched.
4. Poll, in this order: `invalid_grant` when unknown or used,
   `expired_token`, `access_denied`, `slow_down`, and
   `authorization_pending`.
5. Redeem: a poll of an approved sign-in marks it used and inserts a
   session for `jf`, in one transaction, and answers as step 9 of the
   [browser sign-in](6-human-login.md#sign-in-with-the-browser).

### A request to vcs

`auth::Tokens`, before every sync/v1 route but `GET /sync/v1/keys`, and
every gRPC call.

```mermaid
sequenceDiagram
    participant jf
    participant vcs
    participant server
    vcs->>server: GET /oauth/keys, at start and every 10 minutes
    server-->>vcs: KeySet
    jf->>vcs: GET {base}/head, Bearer token
    vcs->>vcs: verify against the cached keys, no call
    vcs-->>jf: 200 Head
```

1. Header: `Authorization: Bearer {token}`, or the `authorization` metadata
   of a gRPC call. Refused: 401 `unauthenticated`, or `UNAUTHENTICATED`.
2. Header of the token: `alg` is `EdDSA` and `kid` names a cached key. An
   unknown `kid` fetches the keys again, at most once a minute. Refused:
   401 `unauthenticated`.
3. Claims: `jsonwebtoken` checks the signature, `iss` against
   `VCS_TOKEN_ISSUER`, `aud` against `jjforge`, and `nbf` and `exp` with a
   leeway of 5 seconds. Refused: 401 `unauthenticated`. vcs logs the
   reason.
4. Scopes: the scopes that `VCS_PRINCIPALS` lists for the principal ID in
   the token's `sub`, or none. vcs never grants scopes by `name`, because a
   person picks their user name at the identity provider. The checks of each route follow, as the
   [push and clone](29-push-and-clone.md) page gives them.

### Sign an operation

Every write of an operation by vcs: a publish and a merge of concurrent
operations. jj's root operation has a fixed ID, so it stays unsigned.

1. Encode the operation with `signature` empty.
2. Sign the bytes with the newest key in `VCS_SIGNING_KEYS`, under the
   namespace `jjforge-operation` with SHA-512, and set `signature` to the
   encoded SSHSIG.
3. Encode again and hash, which gives the operation ID, as before.
   `encode_operation` in the store crate takes the signature next to the
   segments.
4. Read back: the store crate's `decode` re-encodes each object and
   refuses bytes that differ. jj-lib's `Operation` has no `signature`, so
   `decode` carries `signature` over into that check, as it carries
   `segment_ids`, and an operation that vcs signed reads back.

`jf op verify` undoes the steps: it clears `signature`, encodes, and checks
the SSHSIG against the key in the set that it names.

## Persistence

The server adds a table to the schema `identity` of #6:

```text
device(id, device_hash, user_code, org_id,      primary key (id), unique (device_hash),
       client_id, scope, status, principal_id,  unique (user_code) where status = 'pending'
       interval_seconds, polled_at, expires_at)
```

- `store.v1.Operation` holds the signature of each operation that vcs
  writes, in the object store.
- vcs keeps the last key set it fetched in `{VCS_CACHE}/keys.json`, and
  replaces it through a rename, so a crash leaves the old file or the new
  one.
- `jf` keeps one entry per forge in
  `$XDG_CONFIG_HOME/jjforge/credentials.toml`, with mode 0600.

## Architecture

```yaml table
- Part: server, vcs
  Item: VcsPrincipalInterceptor
  Role: Sends the server's own token, so the `vcs` module depends on `identity`.
- Part: vcs, auth
  Item: Keys, Tokens, Claims, Principals
  Role: >
    Fetch and cache the key set, verify a token, and grant the scopes of a
    verified `sub`.
- Part: vcs, sign
  Item: OperationSigner
  Role: Signs each operation that the store crate writes, and serves `GET /sync/v1/keys`.
- Part: store crate, op
  Item: verify_operation
  Role: Checks an operation's SSHSIG against a key set, for `jf op verify`.
- Part: jf, commands
  Item: login, logout, op verify
  Role: The commands of this page.
- Part: jf, forge
  Item: Credentials
  Role: The credentials file, its lock, and the refresh before a request.
```

vcs adds `VCS_TOKEN_KEYS`, the address of `/oauth/keys`, `VCS_TOKEN_ISSUER`,
and `VCS_SIGNING_KEYS`, a directory of OpenSSH Ed25519 keys named by ID.
`deploy/twins/keys/` holds the test keys of both binaries.

## Libraries

### `jsonwebtoken` 12.0.0

vcs verifies tokens with `jsonwebtoken`, with the feature `rust_crypto` and
without the default `use_pem`.

- Calls: `decode_header` for `alg` and `kid`, then `decode::<Claims>` with
  a `DecodingKey` per key.
- `DecodingKey::from_ed_components` takes the key as base64url, so vcs
  decodes the hex of `publicKey` and encodes it again.
- `Validation::new(Algorithm::EdDSA)` limits the algorithm. vcs calls
  `set_issuer` and `set_audience`, sets `validate_nbf`, sets `leeway` from
  its default of 60 down to 5, and requires `exp`, `nbf`, `iss`, `aud`, and
  `sub` with `set_required_spec_claims`.
- `Claims` holds `sub`, `name`, `sid` as optional, and `scope`.
- Unused: encoding, JWK, and PEM.

### `ssh-key` 0.6.7

vcs signs operations and the store crate verifies them, with the features
`ed25519` and `std`.

- Calls: `PrivateKey::read_openssh_file`, `PrivateKey::sign(namespace,
  HashAlg::Sha512, msg)`, `PublicKey::verify`, `PublicKey::to_openssh` for
  `ForgeKey.public_key`, and `SshSig` through `Encode` and `Decode` for
  `Operation.signature`.
- Unused: certificates, until ADR 0007's authority uses them in #173, and
  every algorithm but Ed25519.

## Compatibility

- Until #164, vcs takes a bare name. The #164 build switches vcs, the
  helpers of `e2e/cli/forge.bash`, and `deploy/twins/principals` in one PR.
- An older `jf` sends `JJFORGE_TOKEN` as a name, and a vcs after #164
  refuses it with 401. Nothing older is deployed.
- `store.v1.Operation` gains `signature` as field 16. A `jf` from before
  the build of #163 refuses a signed operation. Its `codec::decode`
  re-encodes every object it reads, through the op store and on fetch, and
  answers `NotCanonical` when the bytes differ, and the bytes lack the
  field it doesn't know. The build of #163 carries the field in `decode`
  in the same PR that makes vcs sign, so a `jf` from an earlier release
  upgrades, as it must for #164.

## Operations

- vcs counts refused tokens by reason and key fetches by outcome.
- Rotate a signing key: add the new key to `JJFORGE_TOKEN_KEYS` and
  restart. Wait 10 minutes, so every vcs holds it. The newest ID signs from
  then on. Remove the old key 15 minutes later, when its last token
  expires.

## Failures

A vcs replica that starts while the server is down verifies with the keys
in its cache directory. A replica on a new node has an empty cache, and
refuses every request until the server answers.

A vcs that loses its signing key writes no operation until it returns,
because an unsigned operation would fail `jf op verify`.

A `jf` that loses the answer of a refresh holds a used refresh token. Its
next refresh ends the session, and the person runs `jf login` again.

## Tests

- A test of `Devices` polls after 15 minutes and gets `expired_token`, as
  9.9 requires.
- A Vitest test of `/device` signs in first and sends the decision, as
  9.16 requires.
- An integration test of vcs's `Keys` with a server twin that answers once
  and then fails keeps the first keys, as 12.3 requires.
- A unit test of vcs's `Keys` starts with an empty cache directory and an
  unreachable server, refuses a valid token, and accepts it once the server
  answers, as 12.6 requires.
- Unit tests of vcs's `Tokens` refuse an expired token, a future `nbf`, a
  wrong `iss` and `aud`, a missing `exp`, and an `HS256` token signed with
  the public key as its secret.
- A unit test of `verify_operation` changes one byte of a signed operation
  and gets `invalid`, and one without a signature gets `unsigned`, as 163.4
  requires.
- A unit test of the codec decodes a signed operation and gets the same
  bytes back, as 163.5 requires.
- A test of `jf` with a moving clock finds the session ended at hour 12, as
  161.5 requires.

## Alternatives

### How a device is approved

```yaml table
- Option: A form that sends the code through the provider again
  Cost: Another site can post the form for a person who is signed in there.
- Option: A request from the signed-in web app, with its token
  Cost: The person signs in to the web app first. Chosen.
```

### How `jf` signs in

```yaml table
- Option: A loopback redirect to `127.0.0.1`, as RFC 8252 describes
  Cost: Fails over SSH and in a container, so `jf` needs the device flow anyway.
- Option: The device flow on every machine
  Cost: The person types a code even when a browser is at hand. Chosen.
```

### Where `jf` keeps the tokens

```yaml table
- Option: The system's credential store
  Cost: >
    A different API on each system, and none on a server without a
    desktop.
- Option: A file that only its owner can read
  Cost: Any program of the same user reads it. Chosen.
```
