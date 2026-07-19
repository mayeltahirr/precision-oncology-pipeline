"""
pipeline.py

The actual entry point. Run this and it does everything:

    python src/pipeline.py data/sample.vcf --sample-id 1 --test-id 1

parse -> match -> load -> (optionally close out the test) -> print any
drug matches. Each of those steps lives in its own module and gets tested
on its own, so this file stays dumb on purpose -- it's just wiring.
"""

import argparse
import logging
import sys
from datetime import date

from db import get_connection
from loader import load_sample_mutations, mark_test_complete
from matcher import match_variants
from parser import parse_vcf, print_summary

logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")
logger = logging.getLogger(__name__)


# Approved-drug lookup for whatever got loaded onto this sample. Could
# have made this its own module but it's one query, felt like overkill.
DRUG_MATCH_QUERY = """
SELECT DISTINCT d.drug_name, d.approval_status, m.mutation_name
FROM sample_mutation sm
JOIN mutation m ON m.mutation_id = sm.mutation_id
JOIN drug_mutation_target dmt ON dmt.mutation_id = m.mutation_id
JOIN drug d ON d.drug_id = dmt.drug_id
WHERE sm.sample_id = %s
ORDER BY d.approval_status, d.drug_name;
"""


def run(vcf_path, sample_id, test_id=None, min_signal=None):
    df = parse_vcf(vcf_path)
    print_summary(df)

    with get_connection() as conn:
        kwargs = {"min_signal": min_signal} if min_signal is not None else {}
        matched = match_variants(conn, df, **kwargs)
        load_sample_mutations(conn, sample_id, matched)

        if test_id is not None:
            mark_test_complete(conn, test_id, date.today())

        report_drug_matches(conn, sample_id)


def report_drug_matches(conn, sample_id):
    with conn.cursor() as cur:
        cur.execute(DRUG_MATCH_QUERY, (sample_id,))
        rows = cur.fetchall()

    if not rows:
        print(f"\nNo drug matches for sample_id {sample_id} yet.\n")
        return

    print(f"\nDrug matches for sample_id {sample_id}:")
    for drug_name, approval_status, mutation_name in rows:
        print(f"  - {drug_name} ({approval_status}) targets {mutation_name}")
    print()


def main():
    ap = argparse.ArgumentParser(description="Run the precision oncology variant pipeline.")
    ap.add_argument("vcf_path", help="Path to the input VCF file.")
    ap.add_argument("--sample-id", type=int, required=True, help="tumor_sample.sample_id this VCF belongs to.")
    ap.add_argument("--test-id", type=int, default=None, help="sequencing_test.test_id to mark completed.")
    ap.add_argument("--min-signal", type=float, default=None, help="Override the MIN_SIGNAL_STRENGTH threshold from .env.")
    args = ap.parse_args()

    try:
        run(args.vcf_path, args.sample_id, args.test_id, args.min_signal)
    except Exception:
        logger.exception("Pipeline failed")
        sys.exit(1)


if __name__ == "__main__":
    main()
