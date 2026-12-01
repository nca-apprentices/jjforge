# pending
# A revoke that commits while a request is checked stays. The check of a
# request moves the session's last_used_at, and a write of the whole row it
# read would bring a revoked session back.

bats_require_minimum_version 1.5.0
load forge

@test "11.16 a revoke that commits while a request moves last_used_at stays" {
  local answer access refresh sid
  answer=$(sign_in acme-member acme)
  access=$(jq -r .access_token <<<"$answer")
  refresh=$(jq -r .refresh_token <<<"$answer")
  sid=$(jq -Rr 'split(".")[1] | @base64d | fromjson | .sid' <<<"$access")

  # A request moves last_used_at once it is a minute old, and the access
  # token of compose lives 60 seconds, plus 5 seconds of skew.
  sleep 60

  # The revoke holds the row, as a concurrent refresh does, and commits
  # after the request has read it.
  mise run compose exec -T postgres psql -U postgres -q -c "begin;
    select 1 from identity.session where id = '$sid' for update;
    select pg_sleep(5);
    update identity.session set revoked_at = now() where id = '$sid';
    commit;" >/dev/null 2>&1 &
  sleep 2.5
  curl -s -o /dev/null -H "Authorization: Bearer $access" "$JJFORGE_ENDPOINT/api/v1/me"
  wait

  run curl -sS -o /dev/null -w '%{http_code}' "$JJFORGE_ENDPOINT/oauth/token" \
    -d grant_type=refresh_token -d client_id=web -d "refresh_token=$refresh"
  [ "$output" = 400 ]
}
