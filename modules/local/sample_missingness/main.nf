process SAMPLE_MISSINGNESS {
    tag "${meta.id}"
    label 'process_single'

    conda "bioconda::bcftools=1.25"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/91/914b9b38bbfa22c458ceee6c578fd3d70ee1bffc33d3a064b0663ed4944e7872/data'
        : 'community.wave.seqera.io/library/bcftools_htslib:1.25--130aa7603bf3bf5c' }"

    input:
    tuple val(meta), path(vcf)
    val max_missing

    output:
    tuple val(meta), path("*.keep.txt")       , emit: keep
    tuple val(meta), path("*.missingness.tsv"), emit: tsv
    tuple val("${task.process}"), val('bcftools'), eval("bcftools --version | sed '1!d; s/^.*bcftools //'"), topic: versions, emit: versions_bcftools

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    bcftools query -l ${vcf} > samples.txt

    bcftools query -f '[%SAMPLE\\t%GT\\n]' ${vcf} \\
        | awk -v max=${max_missing} -v keep=${prefix}.keep.txt -v tsv=${prefix}.missingness.tsv '
            BEGIN { FS = OFS = "\\t" }
            NR == FNR { order[++k] = \$1; next }
            { n[\$1]++; if (\$2 ~ /^\\.([\\/|]\\.)?\$/) m[\$1]++ }
            END {
                print "sample", "n_sites", "n_missing", "frac_missing", "kept" > tsv
                for (i = 1; i <= k; i++) {
                    s = order[i]
                    f = n[s] ? m[s] / n[s] : 1
                    kept = (f <= max) ? "yes" : "no"
                    printf "%s\\t%d\\t%d\\t%.4f\\t%s\\n", s, n[s], m[s], f, kept > tsv
                    if (kept == "yes") print s > keep
                }
            }' samples.txt -
    """
}
