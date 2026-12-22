-- Isolated experiment schema; not an authentication or production service.
CREATE TABLE IF NOT EXISTS lab_admission (
    id integer PRIMARY KEY CHECK (id = 1),
    enabled boolean NOT NULL
);

CREATE TABLE IF NOT EXISTS lab_guard (
    resource text PRIMARY KEY,
    owner text,
    epoch bigint NOT NULL CHECK (epoch >= 0),
    lease_deadline timestamptz,
    CHECK ((owner IS NULL) = (lease_deadline IS NULL))
);

CREATE TABLE IF NOT EXISTS lab_config (
    resource text PRIMARY KEY REFERENCES lab_guard(resource),
    config_version bigint NOT NULL CHECK (config_version >= 0),
    desired_limit integer NOT NULL CHECK (desired_limit BETWEEN 1 AND 1000)
);

CREATE TABLE IF NOT EXISTS lab_receipt (
    resource text NOT NULL REFERENCES lab_guard(resource),
    operation_id text NOT NULL CHECK (length(operation_id) > 0),
    intent jsonb NOT NULL,
    accepted_epoch bigint NOT NULL,
    result_version bigint NOT NULL,
    result_value integer NOT NULL,
    outcome text NOT NULL CHECK (outcome = 'desired_configuration_committed'),
    PRIMARY KEY (resource, operation_id)
);

INSERT INTO lab_admission(id, enabled) VALUES (1, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO lab_guard(resource, owner, epoch, lease_deadline)
VALUES ('tenant-demo/pool-1', NULL, 40, NULL)
ON CONFLICT (resource) DO NOTHING;

INSERT INTO lab_config(resource, config_version, desired_limit)
VALUES ('tenant-demo/pool-1', 7, 200)
ON CONFLICT (resource) DO NOTHING;
