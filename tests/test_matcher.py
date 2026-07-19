"""
Matcher tests run against a fake connection/cursor instead of real
Postgres. Figured this was worth the extra setup since it means anyone
can clone the repo and run `pytest` with zero DB config.
"""

import pandas as pd

from matcher import find_gene_id, match_variants, mutation_label


class FakeCursor:
    """Scripted cursor -- give it the return values it should hand back,
    in order, and it plays them back one fetchone() at a time."""

    def __init__(self, results):
        self._results = list(results)

    def execute(self, query, params=None):
        pass  # not bothering to assert on the SQL text itself

    def fetchone(self):
        return self._results.pop(0) if self._results else None

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False


class FakeConnection:
    def __init__(self, cursor_results):
        self._cursor_results = list(cursor_results)

    def cursor(self, *a, **kw):
        next_result = [self._cursor_results.pop(0)] if self._cursor_results else []
        return FakeCursor(next_result)


def test_find_gene_id_not_in_panel():
    conn = FakeConnection([None])
    assert find_gene_id(conn, "NOTAGENE") is None


def test_find_gene_id_blank_symbol_skips_db_entirely():
    conn = FakeConnection([])
    assert find_gene_id(conn, None) is None


def test_find_gene_id_found():
    conn = FakeConnection([(5,)])
    assert find_gene_id(conn, "EGFR") == 5


def test_mutation_label_prefers_protein_change():
    row = {"hgvs_p": "p.Leu858Arg", "chrom": "chr7", "pos": 55191822, "ref": "T", "alt": "G"}
    assert mutation_label(row) == "p.Leu858Arg"


def test_mutation_label_falls_back_to_coords():
    row = {"hgvs_p": None, "chrom": "chr7", "pos": 55191822, "ref": "T", "alt": "G"}
    assert mutation_label(row) == "chr7:55191822T>G"


def test_low_signal_variants_get_filtered_before_any_db_lookup():
    df = pd.DataFrame([
        {"chrom": "chr7", "pos": 1, "ref": "A", "alt": "T", "gene": "EGFR", "hgvs_p": "p.X", "af": 0.01},
    ])
    conn = FakeConnection([])  # if this touches the DB the test blows up
    assert match_variants(conn, df, min_signal=0.05) == []


def test_off_panel_genes_get_skipped():
    df = pd.DataFrame([
        {"chrom": "chr1", "pos": 1, "ref": "A", "alt": "T", "gene": "MADEUPGENE", "hgvs_p": None, "af": 0.5},
    ])
    conn = FakeConnection([None])
    assert match_variants(conn, df, min_signal=0.05) == []
