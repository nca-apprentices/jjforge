# pending
# No log line of the web app holds the code of a sign-in, which both
# redirects carry in their query.

bats_require_minimum_version 1.5.0
load forge

@test "8.25 no log line of the web app holds a code" {
  sign_in acme-member acme >/dev/null

  run bash -c 'mise run compose logs --no-color web 2>&1 | grep -E "[?&]code=[A-Za-z0-9_-]{20,}"'
  [ "$status" -eq 1 ]
}
