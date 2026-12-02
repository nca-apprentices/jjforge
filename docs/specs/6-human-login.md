# Human login

People sign in to the web app through the forge's identity provider, for
[#6](https://github.com/nca-apprentices/jjforge/issues/6). The
server's `identity` module owns sign-in, sessions, and tokens, in the
Postgres schema `identity`, as
[ADR 0002](../adr/0002-state-boundaries-and-tokens.md) decides.

This epic runs on the local setup of `mise run up` alone: the web app, the
server, and the OIDC mock in `deploy/compose.yaml`. Every story but the
last signs in through the mock alone. The last,
[#193](https://github.com/nca-apprentices/jjforge/issues/193), adds GitHub,
which has no OIDC for people and needs a path of its own. The device
sign-in, `jf login`, and vcs come with
[#190](https://github.com/nca-apprentices/jjforge/issues/190).

## Summary

A person signs in to the web app through the forge's identity provider,
and nothing else. The provider says who they are, and jjforge gives them a
session and tokens of its own. The session belongs to the person, and
their memberships decide which organizations they reach. A person lists
their sessions and ends any of them. An owner connects the organization's own provider. The
server already signs in through it, and a later issue requires it.

## Motivation

vcs and the server trust any name a request claims, such as
`Bearer acme_member`. Anyone who knows a name is that person to the forge.
So nobody can use a deployed forge.
[#13](https://github.com/nca-apprentices/jjforge/issues/13) and every later
epic need a person that the forge has checked.

Goals, each one a demo can show:

- A person signs in and sees their name and their organizations.
- A person ends one of their sessions, and it stops working at once.
- An owner connects the organization's identity provider.

## Guide

A hotel names the three parts of a sign-in, and this page uses its words:

- **Reception** is the identity provider. That's the forge's provider,
  or the provider of an organization. Locally both are the OIDC mock, with
  the issuer `http://oidc.localhost:8090/forge` for the forge and one issuer
  per organization, `/acme` and `/other`. Only reception sees the password.
- **The key card** is jjforge's access token. The jjforge server prints it,
  because only jjforge knows which rooms, that is repositories, a person
  may enter.
- **The door** is the jjforge API, and later vcs. It reads the card alone.

### The roles of jjforge

[OAuth 2.0](https://www.rfc-editor.org/rfc/rfc6749) names four roles.
jjforge's server plays two of them, and the API plays a third:

- **Client of the provider.** Toward the forge's provider or an
  organization's, the server is a client. It asks the provider who the
  person is. OpenID Connect, OIDC, is the layer on top of OAuth that
  answers with an ID token.
- **Authorization server.** Toward the web app, and later `jf`, the server
  is the authorization server. It runs `/oauth/authorize` and
  `/oauth/token`, and it issues its own tokens.
- **Resource server.** The API, and later vcs, accept those tokens. They
  trust one issuer, jjforge, whatever provider the person used.
- **Resource owner.** The person.

The server drops the provider's tokens and issues its own:

- The providers differ. Each organization runs its own issuer, and #193
  adds GitHub, which answers no ID token. One token format keeps that
  difference inside the sign-in.
- A provider knows who a person is. jjforge knows what they may do: their
  organizations, roles, and repositories.
- vcs checks a token offline against the keys at `/oauth/keys`, as ADR 0002
  decides. Offline checks work for one known issuer.

### One way in

`/sign-in` offers one button, Sign in, and asks for nothing else. It
signs in at the forge's identity provider, an OIDC issuer that the
server's settings name. The person picks no organization. Their
memberships in jjforge decide which organizations they reach, and `/`
lists them all.

An organization's own provider is a setting of that organization. The
server already signs a person in through it when `/oauth/authorize` names
an `org`, and an owner connects it, for #7. The web app doesn't offer that
sign-in. The issue that follows this epic makes an organization require
its provider when a member opens it, as GitHub's SAML single sign-on does.

### One login inside another

`acme-member` opens `/sign-in` and presses Sign in. The diagram numbers
the requests that the steps send.

- **The outer login**, steps 1 and 5 to 7, is the web app at jjforge.
- **The inner login**, steps 2 to 4, is jjforge at the forge's provider.

Each login is the authorization code flow of OAuth. The client sends the
browser to sign in, the browser comes back with a code, and the client
swaps the code for tokens.

```mermaid
sequenceDiagram
    actor person as acme-member
    participant web as web app
    participant server as jjforge server
    participant idp as the forge's provider
    person->>web: Sign in
    web->>server: 1. GET /oauth/authorize
    server-->>person: 2. redirect to the provider's login page
    person->>idp: log in
    idp-->>person: redirect with code X
    person->>server: 3. GET /oauth/callback with code X
    server->>idp: 4. swap code X for an ID token
    server-->>web: 5. redirect to /callback with code Y
    web->>server: 6. swap code Y for jjforge tokens
    web->>server: 7. GET /api/v1/me with the access token
```

The web app shows `acme-member`. A sign-in through an organization's
provider runs the same steps at that provider.

### What each part of a sign-in guards against

Each login sends the browser away and back, so an attacker can watch or
forge the redirects. Each part below closes one hole, and the
[OAuth security best practice](https://www.rfc-editor.org/rfc/rfc9700)
requires all of them.

- **The code.** A redirect carries a code. A URL leaks into the browser's
  history, logs, and the `Referer` header, so a token there would leak too.
  A code works once, for 60 seconds, and only with the verifier. A leaked
  code buys nothing.
- **The state.** The client sends a random state and checks that the
  redirect brings it back. An attacker could otherwise send the person's
  browser a callback with the attacker's own code, and sign the person in
  as the attacker. The server keeps the hash of its state in the pending
  sign-in.
- **PKCE**, [RFC 7636](https://www.rfc-editor.org/rfc/rfc7636). The client
  makes a random verifier and sends its SHA-256, the challenge, in step 1.
  The swap of the code must send the verifier itself. Only the client that
  started the sign-in knows it, so a thief can't swap a stolen code. The
  web app and `jf` run on the person's machine and can't keep a client
  secret. PKCE takes the secret's place for them.
- **The nonce.** The server sends a random nonce in step 2, and the ID
  token must carry it back. The server refuses an ID token from another
  sign-in.
- **The ID token's checks.** The server checks the token's signature
  against the keys of the provider's discovery document. It also checks:
  - `iss`, the issuer.
  - `aud`, against the client ID.
  - `exp`, the expiry.

  The server refuses a token that another provider or another client got.

Each login has its own state and PKCE pair. The server makes a new
challenge for the provider, so neither login can stand in for the other.

### Three lifetimes

- **The access token** lives 15 minutes. It is a JWT that jjforge signs,
  so the API and vcs check it without asking anyone. Its claim `sid` names
  its session.
- **The refresh token** renews the access token. It is random, and
  Postgres holds only its hash. It works once: a refresh answers a new one,
  and a token used twice ends the session, because only a copy can present
  it again.
- **The session** lives 12 hours and holds the refresh token. Revoke ends
  it. The server reads the session of each request, so it refuses the
  session's access tokens at once.

A short access token bounds what a stolen one is worth. The refresh token
lets the person keep working without signing in every 15 minutes.

### Stay signed in

The web app keeps the access token in memory. The server keeps the
refresh token in the cookie `jjforge_refresh`, which no script can read.
`acme-owner` reloads the page. The web app renews the access token
through the cookie, so they stay signed in. The home page `/` shows their
name and their organizations, `acme` as owner.

The two tokens live in different places because each place guards against
a different attack:

- **The access token goes in the `Authorization` header.** A browser sends
  a cookie with every request to its site, even one that another site
  starts. An API that reads a cookie must guard each route against forged
  requests. Only the script that holds the token sends the header, so the
  API needs no such guard.
- **The access token stays in memory.** A reload loses it, and that costs
  one refresh. In `localStorage`, an injected script could read it.
- **The refresh token goes in a cookie.** It lives 12 hours, so it's the
  token worth stealing. `HttpOnly` hides it from every script. An injected
  script still acts while the page is open. It can't carry the token away
  to use later.
- **The cookie reaches only `/oauth`.** Its attributes limit who sends it:
  - `Path=/oauth` keeps it off every API request.
  - `SameSite=Strict` keeps another site from sending it. No other page
    can refresh or revoke with it.
  - `Secure` keeps it off plain HTTP when the forge runs on `https`.

`jf` holds no cookies, so the answer of `/oauth/token` also carries the
refresh token in its body. The web app ignores that field.

Two tabs share the cookie, and both may refresh at the same moment with
the same token. A refresh that presents the previous token within 10
seconds of its rotation is that second tab. It gets an access token alone,
and the session stays open.

### End a session

`/settings/sessions` lists every session of the person, such as the
laptop's and the phone's. Revoke ends one. The server refuses its access
token at once. Its refresh token gets no new one. Sign out
revokes the session of the cookie and clears the cookie.

### Try it

1. `mise run up`.
2. Open `http://localhost:8080/sign-in` and press Sign in.
3. The OIDC mock shows its login form. Enter `acme-owner` as the user name.
   It asks for no password.
4. The web app shows `acme-owner` and the organization `acme`.
5. Reload the page. The web app still shows `acme-owner`.
6. Sign out, and sign in again as `other-owner`. The web app shows
   `other-owner` and the organization `other`.

The discovery document of the forge's provider at the OIDC mock is at
`http://oidc.localhost:8090/forge/.well-known/openid-configuration`.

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
  Holds: The web app's request, the organization when the request names one, and the server's own state, PKCE pair, and nonce
  Stored or derived: Stored for 10 minutes
- Object: Code Y
  Holds: The principal, the client, the redirect, and the challenge
  Stored or derived: Stored for 60 seconds
- Object: Session
  Holds: The principal, the client, the hashes of two refresh tokens, and when the newer one was issued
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
5. A session belongs to a principal, never to an organization.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> open: code Y swapped for tokens
    open --> open: refresh, or the previous token within 10 seconds
    open --> revoked: revoke, or the previous token after 10 seconds
    open --> ended: 12 hours pass
```


## Requirements

Each issue states its requirement and lists its functional requirements,
each with an ID such as 8.7, which its scenario names.

- [#8](https://github.com/nca-apprentices/jjforge/issues/8) Sign in with the
  browser. Flow: [sign in with the browser](#sign-in-with-the-browser), [a
  request to the server](#a-request-to-the-server), [list the
  organizations](#list-the-organizations). Scenarios:
  [8-browser-sign-in.hurl](../../e2e/http/8-browser-sign-in.hurl) and
  [8-no-code-in-logs.bats](../../e2e/cli/8-no-code-in-logs.bats).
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
- [#193](https://github.com/nca-apprentices/jjforge/issues/193) Sign in
  through an organization that connects GitHub. Flow: [sign in with the
  browser](#sign-in-with-the-browser). Scenario:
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
4. Last, both build #193 with the maintainer: an organization connects
   GitHub as its provider. The issuer `github` of the mock stands in for
   GitHub, so a real GitHub app waits for the deployed forge.

A migration takes the next free Flyway version when its PR merges.

## Out of scope

- The device sign-in, `jf login`, vcs checking tokens, and signed
  operations: [#190](https://github.com/nca-apprentices/jjforge/issues/190).
- Adding members and roles:
  [#13](https://github.com/nca-apprentices/jjforge/issues/13) and
  [#14](https://github.com/nca-apprentices/jjforge/issues/14).
- A sign-in through an organization's provider in the web app, and an
  organization that requires it and refuses a session that signed in at
  the forge's provider: an issue that follows this epic. Until then, any session
  of a member reaches the organization.

## Flow

### Sign in with the browser

1. Client: `client_id` is a configured client, and `redirect_uri` equals
   one it registered, byte for byte. Refused: 400 `invalid`, without a
   redirect.
2. Request: `response_type=code` and an S256 challenge. An `org` names an
   organization with a connection, and its absence means the forge's
   provider. Refused: 302 to the web app with `error=invalid_request`.
3. Pending sign-in: store the hash of a new state, the web app's request,
   the organization, if any, and a new PKCE verifier and nonce of the
   server's own, for 10 minutes.
4. Redirect to the provider's `authorization_endpoint`, from its
   discovery document, with the client ID, the callback
   `{JJFORGE_PUBLIC_URL}/oauth/callback`, `scope=openid`, the new state,
   the nonce, and the new challenge. The provider is the organization's
   connection for an `org`, and otherwise `JJFORGE_PROVIDER_ISSUER` with
   `JJFORGE_PROVIDER_CLIENT_ID`. A connection to GitHub, as #193 needs,
   goes to `JJFORGE_GITHUB_AUTHORIZE_URL` with `JJFORGE_GITHUB_SCOPE`
   instead.
5. Callback: delete the pending sign-in that the state names. Refused: 400
   `invalid` when none is left or it expired. With `error` from the
   provider, redirect to the web app with `error=access_denied`.
6. ID token: swap code X at the provider's `token_endpoint` with the client
   secret and the verifier. Check the ID token's signature against the
   provider's `jwks_uri`, and its `iss`, its `aud` against the client ID,
   its `exp`, and its `nonce`. A failure redirects with `error=server_error`
   or `error=access_denied`. A connection whose issuer is
   `https://github.com`, as #193 needs, swaps code X at
   `JJFORGE_GITHUB_TOKEN_URL` for a GitHub token instead, reads `id` and
   `login` from `JJFORGE_GITHUB_USER_URL`, and drops the token, because
   GitHub has no OIDC for people. Its `sub` is the `id`.
7. Principal: find the principal of the identity `(iss, sub)`. Membership
   doesn't matter, because the session belongs to the principal. Refused:
   302 with `error=access_denied`, and nothing stored.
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
2. A token that matches `previous_hash` less than 10 seconds after
   `rotated_at` comes from a second tab that refreshed at the same moment.
   Answer a new access token without a refresh token, and set no cookie.
   The cookie already holds the newer token.
3. A token that matches `previous_hash` later was used twice: end the
   session. Refused: `invalid_grant`. A token that matches neither hash:
   refused with `invalid_grant`, and the session stays open.
4. Move `refresh_hash` to `previous_hash`, store the hash of a new secret,
   set `rotated_at` and `last_used_at` to now, and answer a new access
   token, in one transaction.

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
2. `sid` names a session that is neither revoked nor ended, read by its
   primary key. The request writes nothing, so `last_used_at` moves only at
   a refresh.
3. Each failure answers 401 `unauthenticated`.

### Connect a provider

1. Role: the caller is an owner. Refused: 404 `not_found` outside the
   organization, and 403 `forbidden` for a member.
2. Discovery: read `{issuer}/.well-known/openid-configuration` within 5
   seconds, without redirects. It names the same issuer and the
   authorization, token, and `jwks_uri` endpoints. The issuer is `https`,
   or `http` on a host that `JJFORGE_INSECURE_ISSUER_HOSTS` lists. Refused: 400
   `invalid`.
3. Issuer: an issuer other than the saved one, while the organization has
   members, is refused: 409 `precondition_failed`.
4. Save the connection, with the secret encrypted.

## Persistence

The schema `identity`, migrated by Flyway from the module's folder.
Principals and sessions don't start with an organization, as ADR 0002
allows for them, and a session names none at all.

```text
org(id, name)                                   primary key (id), unique (name)
member(org_id, principal_id, role)              primary key (org_id, principal_id)
principal(id, kind, name)                       primary key (id), unique (name)
identity(issuer, subject, principal_id,         primary key (issuer, subject)
         signed_in_at)
connection(org_id, issuer, client_id,           primary key (org_id)
           client_secret)
sign_in(state_hash, org_id null, client_id,     primary key (state_hash)
        redirect_uri, client_state,
        code_challenge, scope, verifier,
        nonce, expires_at)
code(code_hash, principal_id, client_id,        primary key (code_hash)
     redirect_uri, code_challenge, scope,
     expires_at)
session(id, principal_id, client_id, scope,     primary key (id)
        refresh_hash, previous_hash,            index (principal_id, id)
        rotated_at, created_at, last_used_at,
        expires_at, revoked_at)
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
  members, each member's identities, and the connections of `acme`, `other`,
  and `octo`. The server's `seed` profile loads it, and compose runs it
  after the migration.

The seed, with its identities at the mock. Each person of `acme` and
`other` has a `sub` of the issuer `forge`, for the web app's sign-in, and
one of their organization's issuer, for the organization's sign-in:

- `acme-owner`, owner of `acme`, as `sub` `acme-owner` of the issuers
  `forge` and `acme`.
- `acme-member`, member of `acme`, as `sub` `acme-member` of the issuers
  `forge` and `acme`.
- `other-owner`, owner of `other`, as `sub` `other-owner` of the issuers
  `forge` and `other`.
- `octo-owner`, owner of `octo`, as GitHub ID 4001, for #193. `octo`
  connects GitHub, as the client `octo-jjforge`.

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
- The forge's identity provider, which `/sign-in` signs in at:
  - `JJFORGE_PROVIDER_ISSUER`, `http://oidc.localhost:8090/forge` in
    compose.
  - `JJFORGE_PROVIDER_CLIENT_ID`, `jjforge` in compose.
  - `JJFORGE_PROVIDER_CLIENT_SECRET`.
- The GitHub sign-in of #193 adds GitHub's endpoints:
  - `JJFORGE_GITHUB_AUTHORIZE_URL`, `JJFORGE_GITHUB_TOKEN_URL`, and
    `JJFORGE_GITHUB_USER_URL`, which compose points at the twin's issuer
    `github`.
  - `JJFORGE_GITHUB_SCOPE`, `read:user` by default. The twin is an OIDC
    mock that refuses a sign-in without `openid`, so compose sets
    `openid read:user`.

The identity provider's twin is `oidc` in `deploy/compose.yaml`, under the
name `oidc.localhost:8090` for both the browser and the server. Postgres is
`postgres`.

## Libraries

### `nimbus-jose-jwt` 10.10 and `tink` 1.24.0

The server signs and checks jjforge's access tokens with Nimbus, whose
Ed25519 code needs `tink` at run time. It uses `OctetKeyPair` for each key,
`SignedJWT` with `JWSAlgorithm.EdDSA`, `Ed25519Signer`, and
`Ed25519Verifier`. `/oauth/keys` lists each key's ID and the hex of its
public half.

The server checks the claims itself, with 5 seconds of skew, and leaves
`DefaultJWTClaimsVerifier` unused. That class reads the time through
`java.util.Date`, which ADR 0003 forbids, and a test couldn't move its
clock.

### `spring-security-oauth2-jose` 7.1.2

The server checks the provider's ID token with
`NimbusJwtDecoder.withJwkSetUri`, with `jwsAlgorithms` set to `RS256` and
`ES256`, because its default accepts `RS256` only. `JwtIssuerValidator`,
`JwtAudienceValidator`, and a `JwtClaimValidator` of the nonce check the
claims. The server reads discovery itself, so it leaves
`withIssuerLocation` and every filter of Spring Security unused.

## Security

- The server draws 32 random bytes for the secrets of a sign-in:
  - the code
  - the state
  - the nonce
  - the refresh token
- The server drops the provider's tokens at once.
- Log lines hold none of the tokens, codes, or secrets of a sign-in. The web
  app's access log names a path without its query or referrer, since both
  carry the codes of a sign-in.
- The refresh cookie is `HttpOnly`, so a script injected into the web app
  can't read it and carry it away. `SameSite=Strict` keeps another site from
  sending it, so no other page can refresh or revoke with it.
- A provider vouches only for identities of its own issuer, because an
  identity is the pair `(iss, sub)`. The administrator of acme's provider
  can sign in as any identity at acme's issuer, but never as a person known
  only by the forge's provider or by another organization's provider.

## Failures

A crash in the callback leaves the person at an error page. They sign in
again. The provider doesn't ask for the password twice.

A crash after code Y is swapped and before the answer leaves a session that
no client holds. It ends after 12 hours and shows in the person's list.

A client that loses the answer of a refresh still holds the previous token.
A retry within 10 seconds gets an access token alone. When that access
token expires, the person signs in again. A later retry ends the session.

Two tabs that refresh through the cookie at the same moment send the same
secret. The second refresh falls within the 10 seconds of the first, so it
gets an access token and the session stays open. A tab that refreshes
after another finds the newer cookie.

## Tests

- A test of `Sessions` with a moving clock swaps code Y after 61 seconds and
  gets `invalid_grant` (8.10).
- A test of `OidcProvider` refuses an ID token with a wrong signature,
  `iss`, `aud`, `exp`, or `nonce`, one at a time.
- Tests of `Sessions` with a moving clock:
  - A refresh at hour 11 gets a token that ends at hour 12. A refresh at
    hour 12 gets `invalid_grant` (11.5).
  - A refresh moves `lastUsedAt`, and a request doesn't (10.4).
  - The previous token gets an access token at second 9 after a rotation.
    At second 10 it ends the session (11.17).
- A test of `Connections` finds the secret encrypted in the table, keeps it
  when a request has none (7.3), and refuses a document that names another
  issuer (7.4).
- A test finds no column for a password or a token of the provider (8.19).
- Vitest tests of the web app, with a mocked API:
  - `/sign-in` starts the sign-in at the forge's provider and asks for no organization (8.20).
  - `/callback` shows the name (8.21).
  - A 401 returns to `/sign-in` (8.22).
  - `/` shows the organizations (8.24).
  - `/settings/sessions` revokes a session (10.8).
  - The web app renews a token and signs out (11.10).
  - The web app restores a session after a reload (11.14).

## Alternatives

### The local provider

```yaml table
- Option: GitHub itself, through a real GitHub app
  Cost: Each developer registers an app before the first sign-in, and GitHub has no OIDC for people.
- Option: The OIDC mock in compose, with one issuer for the forge and one per organization
  Cost: GitHub needs its own path, #193, against the mock's issuer `github`. Chosen.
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
  Cost: The token endpoint reads a cookie. Two tabs share one refresh token. Chosen.
```

### Where a person starts signing in

```yaml table
- Option: The organization first, then its provider, with a session per organization
  Cost: A person in two organizations signs in to each one on its own.
- Option: Email first, with the domain naming the organization
  Cost: A person without a company domain has no organization to find. A domain maps to one organization only.
- Option: An organization's provider at sign-in, beside the forge's, with a session per person
  Cost: The person names an organization before the forge knows who they are.
- Option: The forge's provider alone at sign-in, with a session per person, and an organization's provider later, when it requires one
  Cost: The forge runs or picks a provider of its own. An organization can't yet refuse a session of the forge's provider. Chosen.
```

### How a request checks its session

```yaml table
- Option: Only at refresh, as a stateless token
  Cost: A revoked session works until its access token expires, up to 15 minutes.
- Option: A set of recently revoked sessions in each replica's memory, filled by Postgres NOTIFY
  Cost: Every replica listens. A replica that misses a notification accepts a revoked token until it reloads.
- Option: A read by primary key per request, with no write
  Cost: Each request reads Postgres once. Chosen until a measurement shows that read costs something.
```

### Two tabs that refresh at once

```yaml table
- Option: End the session, as for any reuse
  Cost: A person with two tabs signs in again.
- Option: The web app takes a Web Lock before it refreshes
  Cost: The fix covers the web app alone. A browser without Web Locks still ends the session.
- Option: Accept the previous token for 10 seconds, with an access token alone
  Cost: A thief with a token less than 10 seconds old gets one access token and no refresh token. Chosen.
```

Drawbacks:

- jjforge signs in only people that the seed knows. A person with an
  unknown account waits for #14 to add them.
