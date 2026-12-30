process MATCH_LINES {
    tag "${meta.id}"
    label 'process_single'

    conda "bioconda::bcftools=1.25"
    container "${ workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/91/914b9b38bbfa22c458ceee6c578fd3d70ee1bffc33d3a064b0663ed4944e7872/data'
        : 'community.wave.seqera.io/library/bcftools_htslib:1.25--130aa7603bf3bf5c' }"

    input:
    tuple val(meta), path(missingness)
    path phenotypes

    output:
    tuple val(meta), path("*.keep.txt")             , emit: keep
    tuple val(meta), path("*.line_matching.tsv")    , emit: report
    tuple val(meta), path("*.phenotypes.tsv")       , emit: phenotypes, optional: true

    script:
    def prefix    = task.ext.prefix ?: "${meta.id}"
    def has_pheno = phenotypes ? 1 : 0
    def pheno_in  = phenotypes ?: '/dev/null'
    """
    awk -v has_pheno=${has_pheno} -v pf=${pheno_in} -v prefix=${prefix} '
        BEGIN { OFS = "\\t" }
        FILENAME == pf {
            sub(/\\r\$/, "")
            if (FNR == 1) { trait = \$2; next }
            id = \$1;  gsub(/^[ \\t]+|[ \\t]+\$/, "", id)
            val = \$2; gsub(/^[ \\t]+|[ \\t]+\$/, "", val)
            if (id in seen) { print "ERROR: line " id " appears twice in the phenotype file" > "/dev/stderr"; err = 1; exit 1 }
            seen[id] = 1
            if (val != "" && val != "NA" && val != "na" && val != ".") value[id] = val
            next
        }
        FNR == 1 { next }
        {
            s = \$1; in_vcf[s] = 1
            miss_ok = (\$5 == "yes")
            ph_ok   = has_pheno ? (s in value) : 1
            status  = !miss_ok ? "dropped_missingness" : !ph_ok ? ((s in seen) ? "dropped_no_value" : "dropped_not_in_phenotypes") : "kept"
            rep[++r] = s OFS status
            if (status == "kept") {
                kept++
                print s > (prefix ".keep.txt")
                if (has_pheno) ph[++p] = s OFS value[s]
            }
        }
        END {
            if (err) exit 1
            if (kept == 0) { print "ERROR: no lines left after missingness and phenotype matching" > "/dev/stderr"; exit 1 }
            print "line", "status" > (prefix ".line_matching.tsv")
            for (i = 1; i <= r; i++) print rep[i] > (prefix ".line_matching.tsv")
            for (id in seen) if (!(id in in_vcf)) print id, "phenotype_only" > (prefix ".line_matching.tsv")
            if (has_pheno) {
                print "line", trait > (prefix ".phenotypes.tsv")
                for (i = 1; i <= p; i++) print ph[i] > (prefix ".phenotypes.tsv")
            }
        }' FS=, ${pheno_in} FS='\\t' ${missingness}
    """
}
