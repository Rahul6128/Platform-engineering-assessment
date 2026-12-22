CREATE TABLE applications (
    id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    student_id   BIGINT      NOT NULL,
    job_id       BIGINT      NOT NULL,
    status       TEXT        NOT NULL DEFAULT 'submitted'
                 CHECK (status IN ('submitted','shortlisted','rejected','withdrawn')),
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT one_application_per_job UNIQUE (student_id, job_id)
);

-- Serves "latest 20 for one job": filter by job_id, rows already in newest-first order.
CREATE INDEX applications_job_latest
    ON applications (job_id, submitted_at DESC, id DESC);

-- Insert. Safe under concurrent retries: the database allows only one row.
PREPARE submit_application (BIGINT, BIGINT) AS
INSERT INTO applications (student_id, job_id)
VALUES ($1, $2)
ON CONFLICT (student_id, job_id) DO NOTHING
RETURNING id, status, submitted_at;

-- If the insert returns no row it was a retry: return the existing application.
PREPARE get_application (BIGINT, BIGINT) AS
SELECT id, status, submitted_at FROM applications
WHERE student_id = $1 AND job_id = $2;

PREPARE latest_for_job (BIGINT) AS
SELECT id, student_id, status, submitted_at FROM applications
WHERE job_id = $1
ORDER BY submitted_at DESC, id DESC
LIMIT 20;

/*
Restore test (run monthly and before opening day):
1. Note time T and run: SELECT count(*), max(id) FROM applications WHERE submitted_at < T;
2. Use RDS point-in-time restore to T into a NEW private instance (never over production).
3. Run the same query there and compare results.
4. Check the constraint and index exist (\d applications), and that a duplicate insert adds no row.
5. Record how long it took (RTO) and the latest restorable time (RPO), then delete the copy.
*/
