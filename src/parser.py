"""
parser.py

Turns a VCF into something pandas (and eventually our DB) can work with.

Quick VCF refresher for anyone reading this later (mostly a note to self):
each row is one spot in the genome where a patient's DNA differs from the
reference. Foundation Medicine style reports start from exactly this kind
of file.

One thing that tripped me up at first: a raw VCF straight off a variant
caller does NOT know what gene a variant is in. That info only shows up
if the file has been run through an annotator like snpEff or VEP, which
stuffs it into an INFO field called ANN (sometimes CSQ for VEP). Without
that field there's nothing to match against the gene/mutation tables, so
most of the interesting logic in this file is just digging that field out.
"""

import logging
import sys
from pathlib import Path

import pandas as pd

try:
    from cyvcf2 import VCF
except ImportError:
    # not fatal at import time -- lets the annotation-parsing tests run
    # on a machine that hasn't installed the compiled cyvcf2 wheel yet
    VCF = None

logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")
logger = logging.getLogger(__name__)

# snpEff's ANN format is a pipe-delimited string, documented here:
# https://pcingola.github.io/SnpEff/adds/VCFannotationformat_v1.0.pdf
# field 3 = gene name, field 10 = HGVS protein notation. Zero-indexed.
GENE_FIELD = 3
HGVS_P_FIELD = 10


def parse_vcf(vcf_path):
    if VCF is None:
        raise ImportError("cyvcf2 isn't installed -- pip install -r requirements.txt")

    vcf_path = Path(vcf_path)
    if not vcf_path.exists():
        raise FileNotFoundError(f"File not found: {vcf_path}")

    logger.info(f"Reading: {vcf_path.name}")
    rows = []

    for variant in VCF(str(vcf_path)):
        gene, hgvs_p = parse_annotation(variant)
        rows.append({
            "chrom": variant.CHROM,
            "pos": variant.POS,
            "id": variant.ID or ".",
            "ref": variant.REF,
            "alt": ",".join(variant.ALT) if variant.ALT else ".",
            "qual": variant.QUAL,
            "filter": ";".join(variant.FILTER) if variant.FILTER else "PASS",
            "af": get_info(variant, "AF"),
            "dp": get_info(variant, "DP"),
            "gene": gene,
            "hgvs_p": hgvs_p,
        })

    if not rows:
        logger.warning("No variants found in file.")
        return pd.DataFrame()

    df = pd.DataFrame(rows)
    logger.info(f"Parsed {len(df):,} variants.")
    return df


def parse_annotation(variant):
    """
    Grab gene + protein change from the ANN field, if there is one.
    A variant with no ANN just means it came from an unannotated VCF --
    matcher.py knows how to deal with that (falls back to a coordinate-based
    name instead of a real HGVS one), so we don't raise here.
    """
    ann = get_info(variant, "ANN")
    if not ann:
        return None, None

    # multiple transcripts can each get their own annotation block,
    # comma separated. first one is usually the highest-impact pick,
    # good enough for our purposes -- we're not building a full VEP replacement
    fields = ann.split(",")[0].split("|")

    gene = fields[GENE_FIELD] if len(fields) > GENE_FIELD else None
    hgvs_p = fields[HGVS_P_FIELD] if len(fields) > HGVS_P_FIELD else None
    return gene or None, hgvs_p or None


def get_info(variant, key):
    # cyvcf2 raises KeyError instead of returning None for a missing INFO
    # field, which caught me off guard the first time -- wrapping it here
    # so callers can just treat "missing" as None everywhere else.
    try:
        val = variant.INFO[key]
    except KeyError:
        return None
    return val[0] if isinstance(val, (list, tuple)) else val


def print_summary(df):
    print(f"\nVariants parsed : {len(df):,}")
    print(f"Chromosomes     : {sorted(df['chrom'].unique())}")
    if "gene" in df.columns:
        n_annotated = df["gene"].notna().sum()
        print(f"Annotated       : {n_annotated:,}/{len(df):,} variants have a gene symbol")
    print(f"Columns         : {list(df.columns)}\n")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: python src/parser.py <path_to_vcf_file>")
        sys.exit(1)

    df = parse_vcf(sys.argv[1])
    print_summary(df)
    print(df.head(10).to_string(index=False))
