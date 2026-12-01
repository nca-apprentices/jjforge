# Helpers for the jf scenarios. Each person of the seed names themselves in
# JJFORGE_TOKEN, and vcs grants the scopes of deploy/twins/principals,
# until vcs checks tokens, as #190 plans.

# shellcheck source=../http/vars.env
source "$BATS_TEST_DIRNAME/../http/vars.env"
# sign_in and confirm_device, which the scenarios of #6 call. The build PR of
# #164 makes `as`, `copy`, and `vcs_repo` send a token from sign_in, because
# from then on vcs refuses a bare name.
# shellcheck source=../sign-in.bash
source "$BATS_TEST_DIRNAME/../sign-in.bash"

# The scenarios read no jj configuration of the machine they run on, such as
# `ui.log-word-wrap`, which wraps the lines a scenario parses. `copy` sets
# one per person.
export JJ_CONFIG=/dev/null

# Creates a repository in `acme` as its owner and prints its clone address.
# The name is unique per run, so the suite runs twice on one server.
new_repo() {
  curl -fsS -X POST "$JJFORGE_ENDPOINT/api/v1/orgs/acme/repos" \
    -H "Authorization: Bearer $acme_owner" \
    -H 'content-type: application/json' \
    -d "{\"name\": \"$1-$$-$RANDOM\"}" | jq -r .cloneUrl
}

# Runs a command as a person of the seed, such as `as acme_member jf push`.
as() {
  local person=$1
  shift
  JJFORGE_TOKEN=$person JJ_USER=$person JJ_EMAIL=$person@example.com "$@"
}

# The organizations of the seed, by ID, as the principals' scopes name them.
acme_org=0199c9a0-0000-7000-8000-00000000ac3e

# Creates a repository in `acme` through vcs and prints its clone address,
# until the server creates repositories, as #25 decides.
vcs_repo() {
  local repo
  repo=$(uuidgen | tr '[:upper:]' '[:lower:]')
  grpcurl -plaintext -import-path "$BATS_TEST_DIRNAME/../../contracts/proto" \
    -proto source/v1/repo.proto \
    -H "authorization: Bearer acme_owner" \
    -d "{\"repo\": {\"org_id\": \"$acme_org\", \"repo_id\": \"$repo\"}}" \
    "localhost:${JJFORGE_VCS_PORT:-50052}" source.v1.RepoService/CreateRepo >/dev/null ||
    return
  echo "http://localhost:${JJFORGE_SYNC_PORT:-8081}/sync/v1/$acme_org/$repo"
}

# Runs a jf copy of its own, with its own configuration, as a person of the
# seed, such as `copy acme_member jf push`.
copy() {
  local person=$1
  shift
  printf '[user]\nname = "%s"\nemail = "%s@example.com"\n' "$person" "$person" \
    >"$BATS_TEST_TMPDIR/$person.toml"
  JJ_CONFIG="$BATS_TEST_TMPDIR/$person.toml" JJFORGE_TOKEN=$person "$@"
}

# Signs a person of the seed in through the web app's flow at the OIDC mock,
# such as `sign_in acme-member acme`, and prints the answer of
# `/oauth/token`. The verifier is the example of RFC 7636.
sign_in() {
  local user=$1 org=$2 provider callback code
  provider=$(curl -fsS -o /dev/null -w '%{redirect_url}' -G "$JJFORGE_ENDPOINT/oauth/authorize" \
    -d response_type=code -d client_id=web --data-urlencode "redirect_uri=$JJFORGE_ENDPOINT/callback" \
    -d state=scenario -d "org=$org" -d code_challenge_method=S256 \
    -d code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM)
  callback=$(curl -fsS -o /dev/null -w '%{redirect_url}' --data-urlencode "username=$user" "$provider")
  code=$(curl -fsS -o /dev/null -w '%{redirect_url}' "$callback" | sed -E 's/.*[?&]code=([^&]+).*/\1/')
  curl -fsS "$JJFORGE_ENDPOINT/oauth/token" -d grant_type=authorization_code -d client_id=web \
    -d "code=$code" --data-urlencode "redirect_uri=$JJFORGE_ENDPOINT/callback" \
    -d code_verifier=dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk
}
