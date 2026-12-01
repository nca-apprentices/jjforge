# pending
# A person signs in on a machine without a browser. The program asks for a
# device code, shows a short code, and asks again until the person approves
# it in the web app on another device, as RFC 8628 decides. Here the
# requests of the program and of the web app take turns.

# 9.1 jf starts a device sign-in for acme and gets the code to show.
POST {{server}}/oauth/device
[Form]
client_id: jf
org: acme
scope: read write
HTTP 200
[Captures]
device_code: jsonpath "$.device_code"
user_code: jsonpath "$.user_code"
[Asserts]
jsonpath "$.user_code" matches "^[BCDFGHJKLMNPQRSTVWXZ]{4}-[BCDFGHJKLMNPQRSTVWXZ]{4}$"
jsonpath "$.verification_uri" == "{{server}}/device"
jsonpath "$.verification_uri_complete" == "{{server}}/device?user_code={{user_code}}"
jsonpath "$.expires_in" == 900
jsonpath "$.interval" == 5

# 9.2 Until the person confirms, jf hears `authorization_pending`.
POST {{server}}/oauth/token
[Form]
grant_type: urn:ietf:params:oauth:grant-type:device_code
client_id: jf
device_code: {{device_code}}
HTTP 400
[Asserts]
jsonpath "$.error" == "authorization_pending"

# 9.6 A jf that asks again within the interval hears `slow_down`, and must
# wait 5 seconds longer from then on.
POST {{server}}/oauth/token
[Form]
grant_type: urn:ietf:params:oauth:grant-type:device_code
client_id: jf
device_code: {{device_code}}
HTTP 400
[Asserts]
jsonpath "$.error" == "slow_down"

# On the other device, acme-member signs in to the web app.
GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: device-{{run}}
org: acme
code_challenge: E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
code_challenge_method: S256
HTTP 302
[Captures]
member_provider: header "Location"

POST {{member_provider}}
[Form]
username: acme-member
HTTP 302
[Captures]
member_callback: header "Location"

GET {{member_callback}}
HTTP 302
[Captures]
member_code: header "Location" regex "[?&]code=([^&]+)"

POST {{server}}/oauth/token
[Form]
grant_type: authorization_code
client_id: web
code: {{member_code}}
redirect_uri: {{server}}/callback
code_verifier: dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
HTTP 200
[Captures]
member: jsonpath "$.access_token"

# 9.3 The page shows which client waits, for the code in any case and
# without the dash.
GET {{server}}/api/v1/me/device-authorizations/{{user_code}}
Authorization: Bearer {{member}}
HTTP 200
[Asserts]
jsonpath "$.client" == "jf"
jsonpath "$.scope" == "read write"
jsonpath "$.expiresAt" isIsoDate

# 9.12 A member of another organization finds no such code.
GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: outsider-{{run}}
org: other
code_challenge: E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
code_challenge_method: S256
HTTP 302
[Captures]
outsider_provider: header "Location"

POST {{outsider_provider}}
[Form]
username: other-owner
HTTP 302
[Captures]
outsider_callback: header "Location"

GET {{outsider_callback}}
HTTP 302
[Captures]
outsider_code: header "Location" regex "[?&]code=([^&]+)"

POST {{server}}/oauth/token
[Form]
grant_type: authorization_code
client_id: web
code: {{outsider_code}}
redirect_uri: {{server}}/callback
code_verifier: dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
HTTP 200
[Captures]
outsider: jsonpath "$.access_token"

GET {{server}}/api/v1/me/device-authorizations/{{user_code}}
Authorization: Bearer {{outsider}}
HTTP 404
[Asserts]
jsonpath "$.code" == "not_found"

# 9.14 Deciding needs a token, so a form on another site decides nothing.
PUT {{server}}/api/v1/me/device-authorizations/{{user_code}}
{
  "decision": "approve"
}
HTTP 401
[Asserts]
jsonpath "$.code" == "unauthenticated"

# 9.4 The person approves.
PUT {{server}}/api/v1/me/device-authorizations/{{user_code}}
Authorization: Bearer {{member}}
{
  "decision": "approve"
}
HTTP 204

# 9.15 A second decision finds nothing pending.
PUT {{server}}/api/v1/me/device-authorizations/{{user_code}}
Authorization: Bearer {{member}}
{
  "decision": "deny"
}
HTTP 404
[Asserts]
jsonpath "$.code" == "not_found"

# 9.5 jf, waiting out its interval, gets its tokens, for the person who
# confirmed.
POST {{server}}/oauth/token
[Options]
delay: 11000
[Form]
grant_type: urn:ietf:params:oauth:grant-type:device_code
client_id: jf
device_code: {{device_code}}
HTTP 200
[Captures]
access: jsonpath "$.access_token"
[Asserts]

GET {{server}}/api/v1/me
Authorization: Bearer {{access}}
HTTP 200
[Asserts]
jsonpath "$.name" == "acme-member"

# 9.8 A device code gives tokens once.
POST {{server}}/oauth/token
[Form]
grant_type: urn:ietf:params:oauth:grant-type:device_code
client_id: jf
device_code: {{device_code}}
HTTP 400
[Asserts]
jsonpath "$.error" == "invalid_grant"

# 9.12 A code that nobody issued is not found.
GET {{server}}/api/v1/me/device-authorizations/qqqqqqqq
Authorization: Bearer {{member}}
HTTP 404
[Asserts]
jsonpath "$.code" == "not_found"

# 9.13 A malformed code is invalid.
GET {{server}}/api/v1/me/device-authorizations/1234
Authorization: Bearer {{member}}
HTTP 400
[Asserts]
jsonpath "$.code" == "invalid"

# 9.10 A device sign-in needs an organization.
POST {{server}}/oauth/device
[Form]
client_id: jf
scope: read write
HTTP 400
[Asserts]
jsonpath "$.error" == "invalid_request"

# 9.11 Only jf signs in with a device code.
POST {{server}}/oauth/device
[Form]
client_id: web
org: acme
HTTP 400
[Asserts]
jsonpath "$.error" == "invalid_client"

# 9.7 When the person denies, jf hears `access_denied`.
POST {{server}}/oauth/device
[Form]
client_id: jf
org: acme
HTTP 200
[Captures]
device_code: jsonpath "$.device_code"
user_code: jsonpath "$.user_code"

PUT {{server}}/api/v1/me/device-authorizations/{{user_code}}
Authorization: Bearer {{member}}
{
  "decision": "deny"
}
HTTP 204

POST {{server}}/oauth/token
[Form]
grant_type: urn:ietf:params:oauth:grant-type:device_code
client_id: jf
device_code: {{device_code}}
HTTP 400
[Asserts]
jsonpath "$.error" == "access_denied"
