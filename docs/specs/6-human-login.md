# Human login

People sign in to the web app through their organization's identity
provider, for [#6](https://github.com/nca-apprentices/jjforge/issues/6). The
server's `identity` module owns sign-in, sessions, and tokens, in the
Postgres schema `identity`, as
[ADR 0002](../adr/0002-state-boundaries-and-tokens.md) decides.

This epic runs on the local setup of `mise run up` alone: the web app, the
server, and the OIDC mock in `deploy/compose.yaml`. One story,
[#193](https://github.com/nca-apprentices/jjforge/issues/193), needs a real
provider, GitHub, and comes last. The device sign-in, `jf login`, and vcs come
with [#190](https://github.com/nca-apprentices/jjforge/issues/190).

## Summary

A person picks their organization in the web app and signs in at the
organization's identity provider. The provider says who they are with an ID
token, and jjforge gives them a session and tokens of its own. A person
lists their sessions and ends any of them, and an owner connects
the organization's provider.

## Motivation

vcs and the server trust any name a request claims, such as
`Bearer acme_member`. Anyone who knows a name acts as that person, so
nobody can use a deployed forge.
[#13](https://github.com/nca-apprentices/jjforge/issues/13) and every later
epic need a person that the forge has checked.

Goals, each one a demo can show:

- A member of `acme` signs in to the web app and sees their name.
- A person ends one of their sessions, and it stops working at once.
- An owner connects the organization's identity provider.

## Guide

This page uses the words of the deck that the apprentices saw, "How
login works." Its hotel stays the same here:

- **Reception** is the identity provider. Locally that's the OIDC mock,
  with one issuer per organization: `http://oidc.localhost:8090/acme` and
  `/other`. Only reception sees the password.
- **The key card** is jjforge's access token. The jjforge server prints it,
  because only jjforge knows which rooms, that is repositories, a person
  may enter.
- **The door** is the jjforge API, and later vcs. It reads the card and
  never asks for the passport.

So the jjforge server plays both roles of the deck. Toward the
organization's identity provider it is an OIDC client, and toward the web
app it is the OAuth authorization server.

### One login inside another

`acme-member` opens the web app, enters `acme`, and presses Sign in. Seven
steps follow, with the numbers of the deck's requests slide. Steps 1, 5, 6,
and 7 are the outer login, the web app at jjforge. Steps 2, 3, and 4 are
the inner login, jjforge at acme's identity provider. Each login is the
deck's five steps once.

```mermaid
sequenceDiagram
    actor person as acme-member
    participant web as web app
    participant server as jjforge server
    participant idp as acme's identity provider
    person->>web: Sign in, organization acme
    web->>server: 1. GET /oauth/authorize
    server-->>person: 2. redirect to acme's login page
    person->>idp: log in
    idp-->>person: redirect with code X
    person->>server: 3. GET /oauth/callback with code X
    server->>idp: 4. swap code X for an ID token
    server-->>web: 5. redirect to /callback with code Y
    web->>server: 6. swap code Y for jjforge tokens
    web->>server: 7. GET /api/v1/me with the access token
```

Both swaps have their own state and PKCE pair. The server also sends a
nonce in step 2 and checks the ID token's signature with the provider's
`/jwks` keys in step 4. The web app then shows `acme-member`.

### Stay signed in

The web app keeps the access token in memory, and the server keeps the
refresh token in the cookie `jjforge_refresh`, which no script can read.
`acme-owner` reloads the page, and the web app renews the access token
through the cookie, so they stay signed in. The home page `/` shows their
name and their organizations, `acme` as owner.

### End a session

`/settings/sessions` lists every session of the person, such as the
laptop's and the phone's. Revoke ends one. The server then refuses its
access token at once, and its refresh token gets no new one. Sign out
revokes the session of the cookie and clears the cookie.

### Try it

1. `mise run up`.
2. Open `http://localhost:8080/sign-in`, enter `acme`, and press Sign in.
3. The OIDC mock shows its login form. Enter `acme-owner` as the user name. It
   asks for no password.
4. The web app shows `acme-owner` and the organization `acme`.
5. Reload the page. The web app still shows `acme-owner`.

The discovery document of the OIDC mock is at
`http://oidc.localhost:8090/acme/.well-known/openid-configuration`.

## Model

```yaml table
- Object: Organization and member
  Holds: The organization's name, and each member's role
  Stored or derived: Stored. The seed creates them until #14 and #24
- Object: Connection
  Holds: The issuer, the client ID, and the encrypted client secret
  Stored or derived: Stored
- Object: Principal and identity
  Holds: The principal's name, and its issuer and `sub`
  Stored or derived: Stored. The seed creates them until #14
- Object: Pending sign-in
  Holds: The web app's request, and the server's own state, PKCE pair, and nonce
  Stored or derived: Stored for 10 minutes
- Object: Code Y
  Holds: The principal, the client, the redirect, and the challenge
  Stored or derived: Stored for 60 seconds
- Object: Session
  Holds: The principal, the client, and the hashes of two refresh tokens
  Stored or derived: Stored
- Object: Access token
  Holds: The claims of [sign in with the browser](#sign-in-with-the-browser), step 9
  Stored or derived: Signed, never stored
```

Rules:

1. jjforge stores no password and no token of the identity provider.
2. Postgres holds only the SHA-256 of a state, a code, or a refresh token, so a copy of the database signs nobody in.
3. A code and a refresh token each work once.
4. An access token never outlives its session.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> open: code Y swapped for tokens
    open --> open: refresh
    open --> revoked: revoke, or a refresh token used twice
    open --> ended: 12 hours pass
```


## Requirements

Each issue states its requirement and lists its functional requirements,
each with an ID such as 8.7, which its scenario names.

- [#8](https://github.com/nca-apprentices/jjforge/issues/8) Sign in with the
  browser. Flow: [sign in with the browser](#sign-in-with-the-browser), [a
  request to the server](#a-request-to-the-server), [list the
  organizations](#list-the-organizations). Scenario:
  [8-browser-sign-in.hurl](../../e2e/http/8-browser-sign-in.hurl).
- [#10](https://github.com/nca-apprentices/jjforge/issues/10) List and revoke
  sessions. Flow: [revoke](#revoke). Scenario:
  [10-sessions.hurl](../../e2e/http/10-sessions.hurl).
- [#11](https://github.com/nca-apprentices/jjforge/issues/11) A revoked session
  stops working. Flow: [refresh](#refresh), [revoke](#revoke). Scenario:
  [11-revoked-session.hurl](../../e2e/http/11-revoked-session.hurl).
- [#7](https://github.com/nca-apprentices/jjforge/issues/7) Connect an
  organization's identity provider. Flow: [connect a
  provider](#connect-a-provider). Scenario:
  [7-connect-provider.hurl](../../e2e/http/7-connect-provider.hurl).
- [#193](https://github.com/nca-apprentices/jjforge/issues/193) Sign in with
  GitHub. Flow: [sign in with the browser](#sign-in-with-the-browser). Scenario:
  [193-github-sign-in.hurl](../../e2e/http/193-github-sign-in.hurl).

## Build order

Two people build this. A builds the server, and B builds the web app. The
issues of #6 name who is A and who is B. Each step starts with
`/jf-impl <n>`, and the other person reviews the PR with `/jf-review`.

1. B builds #191 first, so the web app calls the API through generated
   functions.
2. Both build #8 together:
   - A builds the server side in the PR that closes #8, in this order:
     1. The migration of the schema `identity`, and the `seed` profile.
     2. The signing keys, and the metadata.
     3. The three `/oauth` routes.
     4. `BearerInterceptor`, and `/api/v1/me`.
   - B builds the compose settings of [Architecture](#architecture),
     `/sign-in`, and `/callback`, in a PR on top of A's branch.
3. Then B builds #10, and A builds #11 and then #7. #10 and #11 both
   change the `Sessions` service, so whoever merges second rebases onto
   the other.
4. The GitHub sign-in of #193 comes last, because it needs a real GitHub
   app.

A migration takes the next free Flyway version when its PR merges.

## Out of scope

- The device sign-in, `jf login`, vcs checking tokens, and signed
  operations: [#190](https://github.com/nca-apprentices/jjforge/issues/190).
- Adding members and roles:
  [#13](https://github.com/nca-apprentices/jjforge/issues/13) and
  [#14](https://github.com/nca-apprentices/jjforge/issues/14).

## Flow

### Sign in with the browser

1. Client: `client_id` is a configured client, and `redirect_uri` equals
   one it registered, byte for byte. Refused: 400 `invalid`, without a
   redirect.
2. Request: `response_type=code`, an S256 challenge, and an `org` with a
   connection. Refused: 302 to the web app with `error=invalid_request`.
3. Pending sign-in: store the hash of a new state, the web app's request,
   and a new PKCE verifier and nonce of the server's own, for 10 minutes.
4. Redirect to the provider's `authorization_endpoint`, from its discovery
   document, with the connection's client ID, the callback
   `{JJFORGE_PUBLIC_URL}/oauth/callback`, `scope=openid`, the new state,
   the nonce, and the new challenge.
5. Callback: delete the pending sign-in that the state names. Refused: 400
   `invalid` when none is left or it expired. With `error` from the
   provider, redirect to the web app with `error=access_denied`.
6. ID token: swap code X at the provider's `token_endpoint` with the client
   secret and the verifier. Check the ID token's signature against the
   provider's `jwks_uri`, and its `iss`, its `aud` against the client ID,
   its `exp`, and its `nonce`. A failure redirects with `error=server_error`
   or `error=access_denied`. For an issuer of `https://github.com`, as #193
   needs, this step swaps code X for a GitHub token instead, reads `id` and
   `login` from GitHub's user API, and drops the token, because GitHub has
   no OIDC for people.
7. Principal: find the identity `(iss, sub)` whose principal is a member of
   the organization. Refused: 302 with `error=access_denied`, and nothing
   stored.
8. Code Y: store its hash for 60 seconds, and redirect to the web app with
   code Y and the web app's state.
9. Token: delete code Y, and check the client, the `redirect_uri`, and the
   verifier. Refused: 400 `invalid_grant`. In the same transaction, insert
   a session that ends in 12 hours. Answer an access token signed with the
   newest key of `JJFORGE_TOKEN_KEYS`. Its header is `alg` `EdDSA`, `typ`
   `at+jwt`, and `kid`. Its claims are `iss`, `aud` set to `jjforge`, `sub`
   set to the principal's ID, `name`, `sid` set to the session's ID,
   `scope`, `iat`, `nbf`, and `exp`, never past the session's end.

### Refresh

1. The token is `jfr_{session}_{secret}`, from the field `refresh_token`,
   or from the cookie `jjforge_refresh` when the field is missing. Refused:
   `invalid_request` when neither holds one. Lock the session's row. Refused:
   `invalid_grant` when it is unknown, revoked, or ended.
2. A token that matches `previous_hash` was used twice: end the session.
   Refused: `invalid_grant`. A token that matches neither hash: refused
   with `invalid_grant`, and the session stays open.
3. Move `refresh_hash` to `previous_hash`, store the hash of a new secret,
   and answer a new access token, in one transaction.

### The refresh cookie

Each answer of `POST /oauth/token` that carries a refresh token also sets
the cookie `jjforge_refresh` to it, with `HttpOnly`, `SameSite=Strict`,
`Path=/oauth`, a `Max-Age` that ends with the session, and `Secure` when
`JJFORGE_PUBLIC_URL` is `https`. The answer still carries the refresh token,
for clients that hold no cookies, such as `jf`. The web app ignores it.

### Revoke

1. `DELETE /api/v1/me/sessions/{id}` locks the row of an open session of
   the person and ends it. Refused: 404 `not_found`.
2. `POST /oauth/revoke` ends the session whose refresh token it gets, in
   the field `token` or else in the cookie, clears the cookie, and answers
   200 whether one matched or not.

### List the organizations

`GET /api/v1/orgs` answers the organizations whose member the caller is,
with the caller's role in each, ordered by name. `next` is the name of the
last one, and a page starts after it.

### A request to the server

`BearerInterceptor` runs before every operation that the contract
protects. It runs as a Spring MVC interceptor, after every servlet filter,
so a 401 carries its `traceresponse` header, as ADR 0005 decides.

1. The header is `Authorization: Bearer {token}`, and the token's
   signature, `iss`, `aud`, `nbf`, and `exp` hold, with 5 seconds of skew.
2. `sid` names a session that is neither revoked nor ended.
3. Each failure answers 401 `unauthenticated`. A request moves the
   session's `last_used_at` when it is more than a minute old, with an
   update of that column alone, so a revoke or a refresh that commits
   meanwhile stays.

### Connect a provider

1. Role: the caller is an owner. Refused: 404 `not_found` outside the
   organization, and 403 `forbidden` for a member.
2. Discovery: read `{issuer}/.well-known/openid-configuration` within 5
   seconds, without redirects. It names the same issuer and the
   authorization, token, and `jwks_uri` endpoints. The issuer is `https`,
   or `http` on a host of `JJFORGE_INSECURE_ISSUER_HOSTS`. Refused: 400
   `invalid`.
3. Issuer: an issuer other than the saved one, while the organization has
   members, is refused: 409 `precondition_failed`.
4. Save the connection, with the secret encrypted.

## Persistence

The schema `identity`, migrated by Flyway from the module's folder.
Principals and sessions don't start with an organization, as ADR 0002
allows for them.

```text
org(id, name)                                   primary key (id), unique (name)
member(org_id, principal_id, role)              primary key (org_id, principal_id)
principal(id, kind, name)                       primary key (id), unique (name)
identity(issuer, subject, principal_id,         primary key (issuer, subject)
         signed_in_at)
connection(org_id, issuer, client_id,           primary key (org_id)
           client_secret)
sign_in(state_hash, org_id, client_id,          primary key (state_hash)
        redirect_uri, client_state,
        code_challenge, scope, verifier,
        nonce, expires_at)
code(code_hash, principal_id, org_id,           primary key (code_hash)
     client_id, redirect_uri, code_challenge,
     scope, expires_at)
session(id, principal_id, org_id, client_id,    primary key (id)
        scope, refresh_hash, previous_hash,     index (principal_id, id)
        created_at, last_used_at, expires_at,
        revoked_at)
```

```mermaid
erDiagram
    org ||--o{ member : has
    principal ||--o{ member : is
    org ||--o| connection : "signs in through"
    principal ||--o{ identity : "is known by"
    principal ||--o{ session : holds
```

- `client_secret` is encrypted with AES-256-GCM under `JJFORGE_SECRETS_KEY`.
- A job deletes expired rows every 10 minutes, and sessions a day after
  they end.
- The seed in `deploy/twins/seed.yaml` holds the organizations, their
  members, each member's identity, and each organization's connection. The
  server's `seed` profile loads it, and compose runs it after the migration.

The seed, with its identities at the mock:

- `acme-owner`, owner of `acme`, as `sub` `acme-owner` of the issuer
  `acme`.
- `acme-member`, member of `acme`, as `sub` `acme-member` of the issuer
  `acme`.
- `other-owner`, owner of `other`, as `sub` `other-owner` of the issuer
  `other`.
- `octo-owner`, owner of `octo`, as GitHub ID 4001 of the issuer `github`,
  for #193.

The mock also knows `acme-member-renamed`, the `sub` of `acme-member` with a
new user name, for 8.5. It knows `squatter`, a `sub` that nobody holds, with
the user name `acme-owner`, for 8.16.

## Architecture

```yaml table
- Part: server, identity
  Item: AuthController, OrgsController
  Role: Override the generated APIs, as ADR 0003 decides.
- Part: server, identity
  Item: OidcProvider
  Role: Read discovery, swap code X, and check the ID token.
- Part: server, identity
  Item: SignIns, Sessions, Connections, Orgs
  Role: The steps of the Flow section, each write in one transaction. Sessions swaps code Y.
- Part: server, identity
  Item: TokenSigner, SigningKeys
  Role: Sign and check jjforge's access tokens.
- Part: server, identity
  Item: BearerInterceptor
  Role: Checks the token of each request.
- Part: server, identity
  Item: Seed, Expiry
  Role: Load `deploy/twins/seed.yaml`, and delete expired rows.
- Part: web
  Item: /, /sign-in, /callback, /settings/sessions
  Role: The pages of the Web app items. The access token stays in memory.
```

The server's settings, which compose sets:

- `JJFORGE_PUBLIC_URL`, `http://localhost:8080` in compose: the forge's
  address in a browser, and the tokens' `iss`.
- `JJFORGE_TOKEN_KEYS`, `/etc/jjforge/keys` in compose, from
  `deploy/twins/keys/server`: a directory of Ed25519 keys. The newest signs.
- `JJFORGE_TOKEN_TTL`: 15 minutes by default, and 60 seconds in compose.
- `JJFORGE_SESSION_TTL`, 12 hours.
- `JJFORGE_SECRETS_KEY`, a fixed test key in compose: 32 bytes in base64
  that encrypt connection secrets.
- `JJFORGE_INSECURE_ISSUER_HOSTS`, `oidc.localhost` in compose: hosts whose
  issuers may use `http`.
- The GitHub sign-in of #193 adds `JJFORGE_GITHUB_AUTHORIZE_URL`,
  `JJFORGE_GITHUB_TOKEN_URL`, and `JJFORGE_GITHUB_USER_URL`, which compose
  points at the twin's issuer `github`.

The identity provider's twin is `oidc` in `deploy/compose.yaml`, under the
name `oidc.localhost:8090` for both the browser and the server. Postgres is
`postgres`.

## Libraries

### `nimbus-jose-jwt` 10.10 and `tink` 1.24.0

The server signs and checks jjforge's access tokens with Nimbus, whose
Ed25519 code needs `tink` at run time. It uses `OctetKeyPair` for each key,
`SignedJWT` with `JWSAlgorithm.EdDSA`, `Ed25519Signer`, `Ed25519Verifier`,
and `DefaultJWTClaimsVerifier` with 5 seconds of skew. `/oauth/keys` lists
each key's ID and the hex of its public half.

### `spring-security-oauth2-jose` 7.1.2

The server checks the provider's ID token with
`NimbusJwtDecoder.withJwkSetUri`, with `jwsAlgorithms` set to `RS256` and
`ES256`, because its default accepts `RS256` only. `JwtIssuerValidator`,
`JwtAudienceValidator`, and a `JwtClaimValidator` of the nonce check the
claims. The server reads discovery itself, so it leaves
`withIssuerLocation` and every filter of Spring Security unused.

## Security

- Each code, state, nonce, and refresh token is 32 random bytes.
- The server drops the provider's tokens at once.
- No log line holds a token, a code, a secret, or a verifier. The web app's
  access log names a path without its query or referrer, since both carry
  the codes of a sign-in.
- The refresh cookie is `HttpOnly`, so a script injected into the web app
  can't read it and carry it away. `SameSite=Strict` keeps another site from
  sending it, so no other page can refresh or revoke with it.

## Failures

A crash in the callback leaves the person at an error page. They sign in
again, and the provider doesn't ask twice.

A crash after code Y is swapped and before the answer leaves a session that
no client holds. It ends after 12 hours and shows in the person's list.

A client that loses the answer of a refresh holds a used refresh token. Its
next refresh ends the session, and the person signs in again.

Two tabs that refresh through the cookie at the same moment send the same
secret, so the second refresh ends the session, and the person signs in
again. A tab that refreshes after another finds the newer cookie.

## Tests

- A test of `Sessions` with a moving clock swaps code Y after 61 seconds and
  gets `invalid_grant` (8.10).
- A test of `OidcProvider` refuses an ID token with a wrong signature,
  `iss`, `aud`, `exp`, or `nonce`, one at a time.
- A test of `Sessions` with a moving clock refreshes at hour 11 and gets a
  token that ends at hour 12, and gets `invalid_grant` at hour 12 (11.5). It
  also moves `lastUsedAt` once a minute at most (10.4), and a revoke that
  holds the row while a request checks it stays (11.16).
- A test of `Connections` finds the secret encrypted in the table, keeps it
  when a request has none (7.3), and refuses a document that names another
  issuer (7.4).
- A test finds no column for a password or a token of the provider (8.19).
- Vitest tests of the web app, with a mocked API: `/sign-in` starts the
  sign-in, `/callback` shows the name, and a 401 returns to `/sign-in`
  (8.20 to 8.22). `/` shows the organizations (8.24).
  `/settings/sessions` revokes a session (10.8). The web app renews a token
  and signs out (11.10), and restores a session after a reload (11.14).

## Alternatives

### The local provider

```yaml table
- Option: GitHub, through its OAuth app and user API
  Cost: GitHub signs no person in with OIDC, and local work needs a real app.
- Option: OIDC, against the mock in compose
  Cost: A GitHub sign-in needs its own path, #193. Chosen.
```

### How long an access token lives

```yaml table
- Option: Weeks, as personal access tokens do
  Cost: A stolen token works for weeks.
- Option: 15 minutes, renewed by a refresh token that works once
  Cost: Clients renew in the background. Chosen.
```

### How the server implements OAuth

```yaml table
- Option: Spring Authorization Server
  Cost: It serves routes outside the contract, which ADR 0003 forbids.
- Option: Controllers on the generated API, with Nimbus for the tokens
  Cost: jjforge holds the code of each step. Chosen.
```

### Where the web app keeps the refresh token

```yaml table
- Option: Memory only
  Cost: A reload signs in again.
- Option: localStorage or sessionStorage
  Cost: Any script on the page reads it, so an injected one steals a session of 12 hours.
- Option: An HttpOnly cookie that the server sets
  Cost: The token endpoint reads a cookie, and two tabs that refresh at once end the session. Chosen.
```

Drawbacks:

- A person in two organizations signs in to each one on its own.
