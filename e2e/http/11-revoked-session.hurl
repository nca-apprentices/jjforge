# pending
# An ended session stops working. The server checks the session on every
# request, so it refuses at once. vcs learns of it only when the access
# token expires, which #164 checks.

GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: revoke-{{run}}
code_challenge: E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
code_challenge_method: S256
HTTP 302
[Captures]
provider: header "Location"

POST {{provider}}
[Form]
username: acme-owner
HTTP 302
[Captures]
callback: header "Location"

GET {{callback}}
HTTP 302
[Captures]
code: header "Location" regex "[?&]code=([^&]+)"

# 11.1 The answer of a sign-in carries a refresh token.
POST {{server}}/oauth/token
[Form]
grant_type: authorization_code
client_id: web
code: {{code}}
redirect_uri: {{server}}/callback
code_verifier: dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
HTTP 200
[Captures]
refresh_1: jsonpath "$.refresh_token"
[Asserts]
jsonpath "$.refresh_token" startsWith "jfr_"

# 11.2 A refresh answers a new refresh token, and a new access token.
POST {{server}}/oauth/token
[Form]
grant_type: refresh_token
client_id: web
refresh_token: {{refresh_1}}
HTTP 200
[Captures]
access: jsonpath "$.access_token"
refresh_2: jsonpath "$.refresh_token"
session: jsonpath "$.refresh_token" regex "^jfr_([^_]+)_"
[Asserts]
jsonpath "$.refresh_token" != "{{refresh_1}}"

# 11.8 A secret that the server never issued gets nothing, and the session
# stays open, so knowing a session's ID doesn't end it.
POST {{server}}/oauth/token
[Form]
grant_type: refresh_token
client_id: web
refresh_token: jfr_{{session}}_forged
HTTP 400
[Asserts]
jsonpath "$.error" == "invalid_grant"

POST {{server}}/oauth/token
[Form]
grant_type: refresh_token
client_id: web
refresh_token: {{refresh_2}}
HTTP 200
[Captures]
access: jsonpath "$.access_token"
refresh_3: jsonpath "$.refresh_token"

# 11.3 The person signs out: the client revokes its refresh token, as
# RFC 7009 decides, which ends the session.
POST {{server}}/oauth/revoke
[Form]
token: {{refresh_3}}
token_type_hint: refresh_token
HTTP 200

# 11.4 The server refuses the session's access token at once.
GET {{server}}/api/v1/me
Authorization: Bearer {{access}}
HTTP 401
[Asserts]
jsonpath "$.code" == "unauthenticated"

# 11.6 Its refresh token gets no new tokens.
POST {{server}}/oauth/token
[Form]
grant_type: refresh_token
client_id: web
refresh_token: {{refresh_3}}
HTTP 400
[Asserts]
jsonpath "$.error" == "invalid_grant"

# 11.9 Revoking a token that jjforge doesn't know answers 200 too, so the
# answer tells a caller nothing.
POST {{server}}/oauth/revoke
[Form]
token: jfr_0199c9a1-7c00-7000-8000-000000000000_nothing
HTTP 200

# 11.7 A refresh token used twice ends its session, because only a copy can
# present it again. A reuse within 10 seconds is a second tab, so 11.17
# comes first.
GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: reuse-{{run}}
code_challenge: E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
code_challenge_method: S256
HTTP 302
[Captures]
provider: header "Location"

POST {{provider}}
[Form]
username: acme-owner
HTTP 302
[Captures]
callback: header "Location"

GET {{callback}}
HTTP 302
[Captures]
code: header "Location" regex "[?&]code=([^&]+)"

POST {{server}}/oauth/token
[Form]
grant_type: authorization_code
client_id: web
code: {{code}}
redirect_uri: {{server}}/callback
code_verifier: dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
HTTP 200
[Captures]
stolen: jsonpath "$.refresh_token"

POST {{server}}/oauth/token
[Form]
grant_type: refresh_token
client_id: web
refresh_token: {{stolen}}
HTTP 200
[Captures]
newest: jsonpath "$.refresh_token"
newest_access: jsonpath "$.access_token"

# 11.17 Within 10 seconds, the previous token gets an access token alone,
# and the session stays open.
POST {{server}}/oauth/token
[Form]
grant_type: refresh_token
client_id: web
refresh_token: {{stolen}}
HTTP 200
[Asserts]
jsonpath "$.access_token" exists
jsonpath "$.refresh_token" not exists
header "Set-Cookie" not exists

POST {{server}}/oauth/token
[Options]
delay: 11s
[Form]
grant_type: refresh_token
client_id: web
refresh_token: {{stolen}}
HTTP 400
[Asserts]
jsonpath "$.error" == "invalid_grant"

POST {{server}}/oauth/token
[Form]
grant_type: refresh_token
client_id: web
refresh_token: {{newest}}
HTTP 400
[Asserts]
jsonpath "$.error" == "invalid_grant"

GET {{server}}/api/v1/me
Authorization: Bearer {{newest_access}}
HTTP 401

# 11.11 A sign-in also sets the refresh token in a cookie that no script of
# the web app can read, and that no other site can send.
GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: cookie-{{run}}
code_challenge: E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
code_challenge_method: S256
HTTP 302
[Captures]
provider: header "Location"

POST {{provider}}
[Form]
username: acme-owner
HTTP 302
[Captures]
callback: header "Location"

GET {{callback}}
HTTP 302
[Captures]
code: header "Location" regex "[?&]code=([^&]+)"

POST {{server}}/oauth/token
[Form]
grant_type: authorization_code
client_id: web
code: {{code}}
redirect_uri: {{server}}/callback
code_verifier: dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
HTTP 200
[Asserts]
cookie "jjforge_refresh" startsWith "jfr_"
cookie "jjforge_refresh[HttpOnly]" exists
cookie "jjforge_refresh[SameSite]" == "Strict"
cookie "jjforge_refresh[Path]" == "/oauth"

# 11.12 A refresh without the field reads the cookie, as the web app does
# after a reload.
POST {{server}}/oauth/token
[Form]
grant_type: refresh_token
client_id: web
HTTP 200
[Captures]
cookie_access: jsonpath "$.access_token"
[Asserts]
cookie "jjforge_refresh" startsWith "jfr_"

GET {{server}}/api/v1/me
Authorization: Bearer {{cookie_access}}
HTTP 200

# 11.13 Sign out without the field revokes the session of the cookie and
# clears the cookie.
POST {{server}}/oauth/revoke
[Form]
token_type_hint: refresh_token
HTTP 200
[Asserts]
cookie "jjforge_refresh" == ""

GET {{server}}/api/v1/me
Authorization: Bearer {{cookie_access}}
HTTP 401

# 11.15 With the cookie cleared, a refresh holds no token at all.
POST {{server}}/oauth/token
[Form]
grant_type: refresh_token
client_id: web
HTTP 400
[Asserts]
jsonpath "$.error" == "invalid_request"
