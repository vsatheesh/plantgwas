include { SAMPLE_MISSINGNESS                    } from '../../../modules/local/sample_missingness/main'
include { BCFTOOLS_VIEW as BCFTOOLS_VIEW_LINES } from '../../../modules/nf-core/bcftools/view/main'
include { BCFTOOLS_VIEW                         } from '../../../modules/nf-core/bcftools/view/main'

workflow GENO_PREP {

    take:
    ch_vcf             // channel: [ val(meta), path(vcf) ]
    max_missing_sample // value: maximum fraction of missing calls per line

    main:
    // 1. Measure missing data per line on the unfiltered VCF
    SAMPLE_MISSINGNESS(ch_vcf, max_missing_sample)

    // 2. Drop the failing lines.
    //    This must be its own bcftools run: in a single run, --include expressions
    //    such as F_MISSING are evaluated on all lines, before the subset is applied.
    def ch_lines_in = ch_vcf.join(SAMPLE_MISSINGNESS.out.keep) // [ meta, vcf, keep.txt ]

    BCFTOOLS_VIEW_LINES(
        ch_lines_in.map { meta, vcf, _keep -> [ meta, vcf, [] ] }, // no index needed
        [],                                                        // regions
        [],                                                        // targets
        ch_lines_in.map { _meta, _vcf, keep -> keep }              // lines to keep
    )

    // 3. Marker filters, calculated on the kept lines only
    BCFTOOLS_VIEW(
        BCFTOOLS_VIEW_LINES.out.vcf.map { meta, vcf -> [ meta, vcf, [] ] },
        [],
        [],
        []
    )

    emit:
    vcf         = BCFTOOLS_VIEW.out.vcf      // channel: [ val(meta), path(vcf) ]
    missingness = SAMPLE_MISSINGNESS.out.tsv // channel: [ val(meta), path(tsv) ]
}
