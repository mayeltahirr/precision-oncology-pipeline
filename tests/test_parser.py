"""
Testing the annotation-parsing bit in isolation using a fake variant
object, so I don't need cyvcf2 (or an actual VCF file on disk) just to
check that the ANN-field splitting logic works.
"""

from parser import get_info, parse_annotation


class FakeVariant:
    """Stands in for cyvcf2.Variant -- just enough to exercise our code."""
    def __init__(self, info):
        self.INFO = info


def test_get_info_present():
    v = FakeVariant({"DP": 310})
    assert get_info(v, "DP") == 310


def test_get_info_missing():
    v = FakeVariant({})
    assert get_info(v, "AF") is None


def test_get_info_unwraps_tuple():
    # cyvcf2 returns Number=A fields as a tuple even when there's one value
    v = FakeVariant({"AF": (0.42,)})
    assert get_info(v, "AF") == 0.42


def test_parse_annotation_pulls_gene_and_protein_change():
    ann = "G|missense_variant|MODERATE|EGFR|ENSG00000146648|transcript|ENST00000275493|protein_coding|21/28|c.2573T>G|p.Leu858Arg|2646/5616|2573/3633|858/1210||"
    gene, hgvs_p = parse_annotation(FakeVariant({"ANN": ann}))
    assert gene == "EGFR"
    assert hgvs_p == "p.Leu858Arg"


def test_parse_annotation_no_ann_field():
    gene, hgvs_p = parse_annotation(FakeVariant({}))
    assert gene is None
    assert hgvs_p is None


def test_parse_annotation_takes_first_of_several():
    # multi-transcript variants get one ANN block per transcript
    ann = (
        "G|missense_variant|MODERATE|EGFR|ENSG1|transcript|ENST1|protein_coding|1/1|c.1A>G|p.First|1/1|1/1|1/1||,"
        "G|missense_variant|LOW|EGFR|ENSG1|transcript|ENST2|protein_coding|1/1|c.1A>G|p.Second|1/1|1/1|1/1||"
    )
    _, hgvs_p = parse_annotation(FakeVariant({"ANN": ann}))
    assert hgvs_p == "p.First"
