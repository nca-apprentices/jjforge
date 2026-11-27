# pending
# An owner connects the organization's identity provider. The seed already
# connects acme to its issuer of the OIDC mock, so the owner connects the
# same issuer again with a new secret, and the members keep signing in.

GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: owner-{{run}}
org: acme
code_challenge: E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
code_challenge_method: S256
HTTP 302
[Captures]
owner_provider: header "Location"

POST {{owner_provider}}
[Form]
username: acme-owner
HTTP 302
[Captures]
owner_callback: header "Location"

GET {{owner_callback}}
HTTP 302
[Captures]
owner_code: header "Location" regex "[?&]code=([^&]+)"

POST {{server}}/oauth/token
[Form]
grant_type: authorization_code
client_id: web
code: {{owner_code}}
redirect_uri: {{server}}/callback
code_verifier: dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
HTTP 200
[Captures]
owner: jsonpath "$.access_token"

GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: member-{{run}}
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

# 7.1 The owner saves the provider, and the answer never shows the secret.
PUT {{server}}/api/v1/orgs/acme/identity-provider
Authorization: Bearer {{owner}}
{
  "issuer": "{{oidc}}/acme",
  "clientId": "jjforge",
  "clientSecret": "new-twin-secret"
}
HTTP 200
[Asserts]
jsonpath "$.issuer" == "{{oidc}}/acme"
jsonpath "$.clientId" == "jjforge"
jsonpath "$.clientSecret" not exists

# 7.4 An issuer whose discovery document can't be read changes nothing.
PUT {{server}}/api/v1/orgs/acme/identity-provider
Authorization: Bearer {{owner}}
{
  "issuer": "http://oidc.localhost:1/acme",
  "clientId": "jjforge"
}
HTTP 400
[Asserts]
jsonpath "$.code" == "invalid"

# 7.5 Another issuer is refused while the organization has members.
PUT {{server}}/api/v1/orgs/acme/identity-provider
Authorization: Bearer {{owner}}
{
  "issuer": "{{oidc}}/other",
  "clientId": "jjforge"
}
HTTP 409
[Asserts]
jsonpath "$.code" == "precondition_failed"

# 7.6 A member can't connect a provider.
PUT {{server}}/api/v1/orgs/acme/identity-provider
Authorization: Bearer {{member}}
{
  "issuer": "{{oidc}}/acme",
  "clientId": "jjforge"
}
HTTP 403
[Asserts]
jsonpath "$.code" == "forbidden"

# 7.7 Someone outside acme doesn't see the organization.
PUT {{server}}/api/v1/orgs/acme/identity-provider
Authorization: Bearer {{outsider}}
{
  "issuer": "{{oidc}}/acme",
  "clientId": "jjforge"
}
HTTP 404
[Asserts]
jsonpath "$.code" == "not_found"

# 7.8 A request without a token gets 401.
PUT {{server}}/api/v1/orgs/acme/identity-provider
{
  "issuer": "{{oidc}}/acme",
  "clientId": "jjforge"
}
HTTP 401
[Asserts]
jsonpath "$.code" == "unauthenticated"

# 7.2 Members still sign in, through the saved provider.
GET {{server}}/oauth/authorize
[Query]
response_type: code
client_id: web
redirect_uri: {{server}}/callback
state: again-{{run}}
org: acme
code_challenge: E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM
code_challenge_method: S256
HTTP 302
[Captures]
again_provider: header "Location"

POST {{again_provider}}
[Form]
username: acme-member
HTTP 302
[Captures]
again_callback: header "Location"

GET {{again_callback}}
HTTP 302
[Captures]
again_code: header "Location" regex "[?&]code=([^&]+)"

POST {{server}}/oauth/token
[Form]
grant_type: authorization_code
client_id: web
code: {{again_code}}
redirect_uri: {{server}}/callback
code_verifier: dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
HTTP 200
[Captures]
again: jsonpath "$.access_token"

GET {{server}}/api/v1/me
Authorization: Bearer {{again}}
HTTP 200
[Asserts]
jsonpath "$.name" == "acme-member"
