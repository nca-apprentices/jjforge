CREATE SCHEMA identity;

CREATE TABLE identity.principal
(
  id    UUID NOT NULL,
  kind  TEXT NOT NULL CHECK (kind IN ('human', 'agent', 'component', 'workload')),
  name  TEXT NOT NULL,
  PRIMARY KEY (id),
  UNIQUE (name)
);

CREATE TABLE identity.org
(
  id    UUID NOT NULL,
  name  TEXT NOT NULL,
  PRIMARY KEY (id),
  UNIQUE (name)
);

CREATE TABLE identity.member
(
  org_id        UUID NOT NULL REFERENCES identity.org (id),
  principal_id  UUID NOT NULL REFERENCES identity.principal (id),
  role          TEXT NOT NULL CHECK (role IN ('owner', 'member')),
  PRIMARY KEY (org_id, principal_id)
);

CREATE TABLE identity.identity
(
  issuer    TEXT NOT NULL,
  subject   TEXT NOT NULL,
  principal_id  UUID NOT NULL REFERENCES identity.principal (id),
  signed_in_at  TIMESTAMP WITH TIME ZONE,
  PRIMARY KEY (issuer, subject)
);

CREATE TABLE identity.connection
(
  org_id    UUID NOT NULL REFERENCES identity.org (id),
  issuer    TEXT NOT NULL,
  client_id TEXT NOT NULL,
  client_secret BYTEA NOT NULL,
  PRIMARY KEY (org_id)
);

CREATE TABLE identity.sign_in
(
  state_hash BYTEA NOT NULL,
  org_id UUID REFERENCES identity.org (id),
  client_id TEXT NOT NULL,
  redirect_uri TEXT NOT NULL,
  client_state TEXT NOT NULL,
  code_challenge TEXT NOT NULL,
  scope TEXT NOT NULL,
  verifier TEXT NOT NULL,
  nonce TEXT NOT NULL,
  expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
  PRIMARY KEY (state_hash)
);

CREATE TABLE identity.code
(
  code_hash      BYTEA NOT NULL,
  principal_id   UUID NOT NULL REFERENCES identity.principal (id),
  client_id      TEXT NOT NULL,
  redirect_uri   TEXT NOT NULL,
  code_challenge TEXT NOT NULL,
  scope          TEXT NOT NULL,
  expires_at     TIMESTAMP WITH TIME ZONE NOT NULL,
  PRIMARY KEY (code_hash)
);

CREATE TABLE identity.session
(
  id            UUID NOT NULL,
  client_id     TEXT NOT NULL,
  principal_id  UUID NOT NULL REFERENCES identity.principal (id),
  scope         TEXT NOT NULL,
  previous_hash BYTEA,
  refresh_hash  BYTEA,
  rotated_at    TIMESTAMP WITH TIME ZONE,
  created_at    TIMESTAMP WITH TIME ZONE NOT NULL,
  last_used_at  TIMESTAMP WITH TIME ZONE NOT NULL,
  expires_at    TIMESTAMP WITH TIME ZONE NOT NULL,
  revoked_at    TIMESTAMP WITH TIME ZONE,
  PRIMARY KEY (id)
);

CREATE INDEX session_by_principal_idx ON identity.session (principal_id, id);
