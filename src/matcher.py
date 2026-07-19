"""
matcher.py

The part where a VCF row stops being "chr7, position 55191822, T->G" and
starts being "gene_id 14, mutation_id 108" -- i.e. something our schema
actually understands.

Kept this free of any psycopg2 import on purpose. Everything here just
takes a `conn` object and calls .cursor() on it, so I can throw a fake
connection at it in tests instead of standing up a real Postgres instance
every time I want to check the matching logic.
"""

import logging

from config import MIN_SIGNAL_STRENGTH

logger = logging.getLogger(__name__)


def find_gene_id(conn, gene_symbol):
    """
    None back means "this gene isn't in our panel" -- and that's fine,
    it's a real outcome, not an error. We're not trying to match against
    every gene in the human genome, just the ones our drug/trial data
    actually covers.
    """
    if not gene_symbol:
        return None
    with conn.cursor() as cur:
        cur.execute("SELECT gene_id FROM gene WHERE gene_symbol = %s", (gene_symbol,))
        row = cur.fetchone()
    return row[0] if row else None


def find_or_create_mutation(conn, gene_id, mutation_name, classification="VUS"):
    """
    If we've seen this exact mutation before, reuse its id. If not, insert
    it as VUS (variant of uncertain significance -- the standard "we found
    it, don't know yet if it matters" label in clinical genomics). A human
    curator can come along later and reclassify it as pathogenic/benign/etc.
    """
    with conn.cursor() as cur:
        cur.execute(
            "SELECT mutation_id FROM mutation WHERE gene_id = %s AND mutation_name = %s",
            (gene_id, mutation_name),
        )
        existing = cur.fetchone()
        if existing:
            return existing[0]

        cur.execute(
            """
            INSERT INTO mutation (gene_id, mutation_name, classification)
            VALUES (%s, %s, %s)
            RETURNING mutation_id
            """,
            (gene_id, mutation_name, classification),
        )
        new_id = cur.fetchone()[0]

    logger.info(f"New mutation registered: {mutation_name} (gene_id {gene_id})")
    return new_id


def mutation_label(row):
    """
    Prefer the protein change (p.Leu858Arg) when we have one -- that's what
    a curator would actually recognize. If the VCF wasn't annotated, fall
    back to a coordinate string so we still record *something* rather than
    silently dropping the variant.
    """
    if row.get("hgvs_p"):
        return row["hgvs_p"]
    return f"{row['chrom']}:{row['pos']}{row['ref']}>{row['alt']}"


def match_variants(conn, df, min_signal=MIN_SIGNAL_STRENGTH):
    """
    Runs every row in the parsed VCF through the lookup logic above and
    hands back a list of {mutation_id, signal_strength} dicts, ready for
    loader.load_sample_mutations().

    Anything that doesn't clear the bar -- low allele frequency, gene not
    in our panel -- gets skipped with a log line instead of blowing up the
    whole run. One weird variant shouldn't tank an entire sample's load.
    """
    matched = []
    skipped_low_signal = 0
    skipped_off_panel = 0

    for _, row in df.iterrows():
        af = row.get("af")
        if af is not None and af < min_signal:
            skipped_low_signal += 1
            continue

        gene_id = find_gene_id(conn, row.get("gene"))
        if gene_id is None:
            skipped_off_panel += 1
            continue

        mutation_id = find_or_create_mutation(conn, gene_id, mutation_label(row))
        matched.append({"mutation_id": mutation_id, "signal_strength": af})

    logger.info(
        f"Matched {len(matched)}/{len(df)} variants "
        f"({skipped_low_signal} low-signal, {skipped_off_panel} off-panel)"
    )
    return matched
