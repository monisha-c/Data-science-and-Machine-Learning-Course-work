# Analysis — final locked-model evaluation

## Presentation map (suggested allocation; confirm actual contributions)
Kiran: 00 export integrity; 02 AP verification; primary B/C confusion matrices; paired error transitions; patient bootstrap and confidence interval.
Ezekiel: 01 covariate preparation; cluster-robust logistic regression; adjusted odds ratios and Holm correction; joint Wald test and forest plot; 03 clustering/fairness audit.
Each script starts with a guide to its principal sections. Supporting analyses are retained. Run code in order, not by jumping to the presentation sections.

## Run instructions
1. Finish both updated Models notebooks with the same Python environment. Back up previous statistical_analysis/private_exports and statistical_analysis/outputs outside the project before generating new results. Do not mix runs.
2. Restart and run all cells of Analysis/00_export_for_R.ipynb. It verifies source/model hashes and 12 AP values, then saves fresh private CSVs and their checksums in statistical_analysis/private_exports. These are pseudonymised, not anonymous; do not commit or publish them. Only load trusted joblib files.
3. In RStudio set the working directory to the project root. Install dependencies once:

```r
install.packages(c("jsonlite", "digest", "sandwich", "cluster"))
```

4. Run individually (use lowercase `analysis` if your folder is lowercase):

```r
source("Analysis/01_RQ1_statistical_association.R")
source("Analysis/02_RQ2_model_comparison.R")
source("Analysis/03_clustering_and_fairness.R")
```

Alternatively run `Rscript Analysis/01_RQ1_statistical_association.R` and likewise for 02 and 03. The shared helper locates the project and checks the fresh manifest, CSV hashes and locked model artefacts. Figures are saved rather than opening interactive devices. Open PNGs from statistical_analysis/outputs for presentation.

## Output guide
- RQ1: rq1_adjusted_odds_ratios.csv, rq1_joint_wald.csv, rq1_forest.png, rq1_descriptive.csv, rq1_discordance_boxplots.png.
- RQ2: rq2_all_metrics.csv, rq2_feature_comparison.csv, rq2_AP_comparison.png, rq2_primary_metrics.csv, rq2_confusion_B_C.png, rq2_paired_errors.csv, rq2_primary_bootstrap.csv, rq2_bootstrap.png, rq2_bootstrap_ci.png.
- Supporting: cluster_centres.csv, cluster_test_summary.csv, cluster_profiles.png, cluster_silhouette.csv, demographic_error_audit_R.csv, demographic_FNR_gaps.csv, demographic_FNR_gaps.png, R_session_info.txt.

## Interpretation and limitations
RQ1 is observational association, not causation or treatment appropriateness. The original adjusted model, convergence checks, patient-cluster covariance and Holm adjustment are preserved. Inspect any sparse/singular fit; do not bypass the checks. RQ2 uses 1,000 paired patient bootstrap draws; use the R interval as primary and report the number of valid replicates. Python and R may differ slightly due to RNG. The models use different validation-selected thresholds, so threshold-specific error differences are not attributable solely to discordance. Fairness gaps are descriptive, with small groups suppressed; no subgroup uncertainty intervals or matched-recall analysis are implemented. The three-cluster primary solution is unchanged; training-only silhouette sensitivity is exploratory. Cluster IDs are arbitrary. No test tuning.

## Verification
Python export notebook structure and syntax checked. R code reviewed statically; no R runtime available for execution testing. No new statistical estimates are supplied. Check all output files and record successful execution before updating the paper. Keep private exports and model artefacts local; submit code and approved aggregate figures only.
