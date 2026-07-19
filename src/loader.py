"""
loader.py

Writes matched variants into sample_mutation. This does NOT create a new
patient or sample -- by the time this runs, the sample should already
have a tumor_sample row (and a sequencing_test row, since it went through
sequencing to produce the VCF in the first place). This is the "results
came back" step, not the "patient walked in" step.
"""

import logging

logger = logging.getLogger(__name__)


def sample_exists(conn, sample_id):
    with conn.cursor() as cur:
        cur.execute("SELECT 1 FROM tumor_sample WHERE sample_id = %s", (sample_id,))
        return cur.fetchone() is not None


def load_sample_mutations(conn, sample_id, matched_variants):
    """
    ON CONFLICT DO UPDATE here mostly because I kept re-running the
    pipeline against the same test sample while debugging and didn't want
    it to choke on duplicate keys every time. Bonus: makes it safe to
    re-run for real too, if a pipeline run fails halfway through.
    """
    if not sample_exists(conn, sample_id):
        raise ValueError(
            f"sample_id {sample_id} doesn't exist in tumor_sample yet. "
            "Create the sample (and its sequencing_test row) first."
        )

    count = 0
    with conn.cursor() as cur:
        for v in matched_variants:
            cur.execute(
                """
                INSERT INTO sample_mutation (sample_id, mutation_id, signal_strength)
                VALUES (%s, %s, %s)
                ON CONFLICT (sample_id, mutation_id)
                DO UPDATE SET signal_strength = EXCLUDED.signal_strength
                """,
                (sample_id, v["mutation_id"], v["signal_strength"]),
            )
            count += 1

    logger.info(f"Loaded {count} mutation(s) for sample_id {sample_id}")
    return count


def mark_test_complete(conn, test_id, completion_date, status_name="completed"):
    """
    Flips the sequencing_test row over to completed. Looks up the status_id
    from pipeline_status by name rather than hardcoding a number -- IDENTITY
    columns aren't guaranteed to line up the same way across a fresh DB vs.
    one that's been seeded a bunch of times, learned that one the hard way.
    """
    with conn.cursor() as cur:
        cur.execute("SELECT status_id FROM pipeline_status WHERE status_name = %s", (status_name,))
        row = cur.fetchone()
        if row is None:
            raise ValueError(f"'{status_name}' isn't a valid pipeline status")
        status_id = row[0]

        cur.execute(
            "UPDATE sequencing_test SET status_id = %s, completion_date = %s WHERE test_id = %s",
            (status_id, completion_date, test_id),
        )

    logger.info(f"test_id {test_id} -> '{status_name}' as of {completion_date}")
