# plantgwas v0.1: minimum workable pipeline

One panel, one trait, diploid, with a reference genome and a GFF3. A VCF goes in; significant SNPs and candidate genes come out.

```mermaid
flowchart TD
    %% Inputs
    SS["Samplesheet<br/>one vcf row"]:::input
    PH["Phenotype table<br/>line, adjusted mean"]:::input
    GFF["Gene annotation<br/>GFF3"]:::input
    PAR["Run parameters<br/>maf, max_missing_snp, max_missing_sample,<br/>LD prune window and r2, number of PCs,<br/>alpha, candidate window, kinship_markers"]:::param

    %% Genotype preparation
    GP["GENO_PREP: marker filters<br/>biallelic SNPs, MAF, marker missingness"]:::done
    SF["Sample filter<br/>drop lines with too much missing data"]:::next
    ML["Match line names<br/>keep lines in both VCF and phenotype table"]:::next

    %% Fork: full set vs pruned set
    FULL["Full marker set, unpruned"]:::plan
    PRUNE["LD pruning<br/>for PCA only"]:::plan
    PCA["PCA<br/>PCs used as covariates"]:::plan
    KIN["Kinship matrix<br/>from the full set"]:::plan

    %% Analysis
    GWAS["GWAS: GEMMA mixed model<br/>PCs and kinship as covariates, all markers tested"]:::plan
    THR["Thresholds<br/>Bonferroni and Benjamini-Hochberg FDR"]:::plan

    %% Outputs
    PLOTS["Manhattan and QQ plots"]:::output
    CAND["Candidate genes<br/>genes within the window of each significant SNP"]:::output
    REP["Report: parameters, software versions, QC summaries (MultiQC)"]:::report

    SS --> GP --> SF --> ML
    PH --> ML
    ML --> FULL
    FULL --> PRUNE --> PCA
    FULL --> KIN
    FULL --> GWAS
    PCA --> GWAS
    KIN --> GWAS
    PH -. "matched phenotypes" .-> GWAS
    GWAS --> THR
    THR --> PLOTS
    THR --> CAND
    GFF --> CAND
    PLOTS --> REP
    CAND --> REP
    PAR -. "settings" .-> GP
    PAR -. "settings" .-> GWAS

    classDef input fill:#ffffff,stroke:#5b6b8c,stroke-dasharray:5 3,color:#1b2540
    classDef param fill:#fff8e1,stroke:#b7791f,stroke-dasharray:5 3,color:#1b2540
    classDef done fill:#dcefe0,stroke:#2e7d4f,stroke-width:2px,color:#1b2540
    classDef next fill:#fff1c9,stroke:#b7791f,stroke-width:2px,color:#1b2540
    classDef plan fill:#e8eef7,stroke:#5b6b8c,color:#1b2540
    classDef output fill:#fbe4ec,stroke:#c2185b,stroke-width:2px,color:#1b2540
    classDef report fill:#0b1f4b,stroke:#0b1f4b,color:#ffffff
```

**Legend:** green is built and tested, amber is next to build, blue-grey is planned for v0.1, dashed boxes are inputs, pink boxes are final outputs.

**Rule:** pruned SNPs are used for PCA only. Kinship, GWAS and (later) LD-decay estimation use the full, unpruned marker set.

**Not in v0.1:** GBS and WGS routes, imputation, phenotype mixed models and G×E, multi-locus GWAS models, LD-decay window and locus clumping, genomic prediction, polyploid data, reference-free data.
