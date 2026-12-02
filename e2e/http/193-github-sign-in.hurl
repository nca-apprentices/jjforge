# pending
# A person signs in with their GitHub account, through the organization
# octo of the seed, which connects GitHub as its provider. GitHub has no
# OIDC for people, so jjforge reads who signed in from GitHub's user API.
# The GitHub twin's login form stands in for GitHub's.

# 193.1 jjforge sends the browser to GitHub, with octo's client ID and a
# PKCE challenge of its own, never the client's.
GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: github-{{run}}
org: octo
code_challenge: E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
code_challenge_method: S256
HTTP 302
[Captures]
provider: header "Location"
[Asserts]
header "Location" contains "/github/authorize?"
header "Location" contains "client_id=octo-jjforge"
header "Location" contains "code_challenge_method=S256"
header "Location" not contains "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
header "Location" not contains "github-{{run}}"

# 193.2 The person signs in at the provider, which sends the browser back to
# jjforge's callback.
POST {{provider}}
[Form]
username: octo-owner
HTTP 302
[Captures]
callback: header "Location"
[Asserts]
header "Location" startsWith "{{server}}/oauth/callback?"

# 193.2 The callback reads who signed in and sends the browser to the client,
# with a jjforge code and the client's own state.
GET {{callback}}
HTTP 302
[Captures]
code: header "Location" regex "[?&]code=([^&]+)"
[Asserts]
header "Location" startsWith "{{server}}/callback?"
header "Location" contains "state=github-{{run}}"

# 193.3 The client trades the code and its verifier for tokens.
POST {{server}}/oauth/token
[Form]
grant_type: authorization_code
client_id: web
code: {{code}}
redirect_uri: {{server}}/callback
code_verifier: dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
HTTP 200
[Captures]
access: jsonpath "$.access_token"
[Asserts]
jsonpath "$.token_type" == "Bearer"
jsonpath "$.expires_in" > 0
jsonpath "$.expires_in" <= 900
jsonpath "$.scope" == "read write"

# 193.4 The token names the person.
GET {{server}}/api/v1/me
Authorization: Bearer {{access}}
HTTP 200
[Asserts]
jsonpath "$.name" == "octo-owner"

# 193.6 The person sees the organizations they belong to.
GET {{server}}/api/v1/orgs
Authorization: Bearer {{access}}
HTTP 200
[Asserts]
jsonpath "$.items[0].name" == "octo"

# 193.5 jjforge knows a person by GitHub's numeric ID, never by the login. A
# person who renamed their GitHub account stays the same principal.
GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: renamed-{{run}}
org: octo
code_challenge: E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
code_challenge_method: S256
HTTP 302
[Captures]
provider: header "Location"

POST {{provider}}
[Form]
username: octo-owner-renamed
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
access: jsonpath "$.access_token"

GET {{server}}/api/v1/me
Authorization: Bearer {{access}}
HTTP 200
[Asserts]
jsonpath "$.name" == "octo-owner"

