#!/usr/bin/env python3
"""Generate the tiny test panel used to develop and test the VCF-in route.

Writes, next to this script:
  test_panel.vcf           30 inbred diploid lines, 20 records on Chr01 / Chr02
  test_panel_expected.tsv  answer key: which records and samples the default
                           filters (maf 0.05, max_missing_snp 0.2,
                           max_missing_ind 0.5, biallelic SNPs only) must keep

Every record exercises exactly one filter, so a wrong result points at one
filter. Thresholds are never sitting exactly on a boundary (see comments).

Run:  python3 make_test_panel.py        (then bgzip + tabix, see the tutorial)
"""
import random
from pathlib import Path

HERE = Path(__file__).parent
rng = random.Random(42)  # fixed seed: the file is identical every run

N = 30
SAMPLES = [f"L{i:02d}" for i in range(1, N + 1)]
BAD_SAMPLE = "L30"        # missing at most sites -> dropped by --max_missing_ind 0.5
CONTIGS = {"Chr01": 100000, "Chr02": 80000}

# (case label, number of records, expected outcome, reason)
# Missingness is counted over 30 samples: 3/30 = 0.10 passes, 9/30 = 0.30 fails
# (the limit is 0.2 = 6/30, so neither is on the boundary).
# MAF is over allele counts: 1 carrier of 30 = 0.033 fails, 2 of 30 = 0.067 passes
# (the limit is 0.05, so neither is on the boundary).
CASES = [
    ("pass_common",      9, "keep", "SNP, MAF 0.2-0.5, little missing data"),
    ("pass_alt_major",   1, "keep", "ALT allele is the common one; MAF must fold to 0.1"),
    ("pass_maf_edge",    1, "keep", "2 carriers of 30, MAF 0.067, just above 0.05"),
    ("drop_maf_low",     2, "drop", "1 carrier of 30, MAF 0.033 < 0.05"),
    ("drop_monomorphic", 1, "drop", "no variation, MAF 0"),
    ("drop_missing",     2, "drop", "9 of 30 genotypes missing (0.30 > 0.2)"),
    ("drop_multiallelic", 2, "drop", "two ALT alleles, not biallelic"),
    ("drop_indel",       2, "drop", "indel, not a SNP"),
]

BASES = "ACGT"


def pick_snp_alleles():
    ref = rng.choice(BASES)
    alt = rng.choice([b for b in BASES if b != ref])
    return ref, alt


def genotypes(case):
    """Genotype strings for L01..L29 (L30 is handled separately).

    Inbred lines: calls are 0/0 or 1/1 (2/2 only for multiallelic records).
    """
    lines = list(range(29))  # indexes of L01..L29
    rng.shuffle(lines)
    gt = ["0/0"] * 29

    if case in ("pass_common", "drop_indel"):
        n_alt = rng.choice([6, 8, 10, 12, 14, 15, 9, 11])
        n_missing = rng.choice([0, 1, 2])
        for i in lines[:n_alt]:
            gt[i] = "1/1"
        for i in lines[n_alt:n_alt + n_missing]:
            gt[i] = "./."
    elif case == "pass_alt_major":
        gt = ["1/1"] * 29
        for i in lines[:3]:           # 3 REF carriers
            gt[i] = "0/0"
    elif case == "pass_maf_edge":
        for i in lines[:2]:           # 2 ALT carriers
            gt[i] = "1/1"
    elif case == "drop_maf_low":
        gt[lines[0]] = "1/1"          # 1 ALT carrier
    elif case == "drop_monomorphic":
        pass                          # all 0/0
    elif case == "drop_missing":
        for i in lines[:8]:           # 8 here + L30 missing = 9 of 30
            gt[i] = "./."
        for i in lines[8:18]:
            gt[i] = "1/1"
    elif case == "drop_multiallelic":
        for i in lines[:10]:
            gt[i] = "1/1"
        for i in lines[10:18]:
            gt[i] = "2/2"
    return gt


records = []
for case, count, outcome, reason in CASES:
    for n in range(1, count + 1):
        records.append({"case": case, "n": n, "outcome": outcome, "reason": reason})
rng.shuffle(records)  # mix the cases along the chromosomes

# L30 is missing at 14 of 20 records (70% > 0.5), always at drop_missing records.
forced = [i for i, r in enumerate(records) if r["case"] == "drop_missing"]
others = [i for i in range(len(records)) if i not in forced]
l30_missing = set(forced) | set(rng.sample(others, 12))

# Place records: first half on Chr01, second half on Chr02, 2 kb apart.
rows = []
for idx, rec in enumerate(records):
    chrom = "Chr01" if idx < 10 else "Chr02"
    pos = 1000 + (idx % 10) * 2000
    case = rec["case"]
    if case == "drop_indel":
        ref, alt = rng.choice([("AT", "A"), ("G", "GTT")])
    elif case == "drop_multiallelic":
        ref = rng.choice(BASES)
        alt = ",".join(rng.sample([b for b in BASES if b != ref], 2))
    else:
        ref, alt = pick_snp_alleles()
    gt = genotypes(case)
    gt.append("./." if idx in l30_missing else "0/0")   # L30
    vid = f"{case}_{rec['n']}"
    rows.append((chrom, pos, vid, ref, alt, gt, rec))

rows.sort(key=lambda r: (r[0], r[1]))

with open(HERE / "test_panel.vcf", "w") as vcf:
    vcf.write("##fileformat=VCFv4.2\n")
    vcf.write("##source=make_test_panel.py\n")
    for c, length in CONTIGS.items():
        vcf.write(f"##contig=<ID={c},length={length}>\n")
    vcf.write('##FORMAT=<ID=GT,Number=1,Type=String,Description="Genotype">\n')
    vcf.write("#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\t" + "\t".join(SAMPLES) + "\n")
    for chrom, pos, vid, ref, alt, gt, _ in rows:
        vcf.write(f"{chrom}\t{pos}\t{vid}\t{ref}\t{alt}\t50\tPASS\t.\tGT\t" + "\t".join(gt) + "\n")

with open(HERE / "test_panel_expected.tsv", "w") as key:
    key.write("chrom\tpos\tid\tcase\texpected\treason\n")
    for chrom, pos, vid, _, _, _, rec in rows:
        key.write(f"{chrom}\t{pos}\t{vid}\t{rec['case']}\t{rec['outcome']}\t{rec['reason']}\n")
    key.write(f"sample\t{BAD_SAMPLE}\t{BAD_SAMPLE}\tbad_sample\tdrop\t"
              f"missing at {len(l30_missing)} of {len(rows)} records (> 0.5)\n")

print(f"wrote {len(rows)} records x {N} samples")
