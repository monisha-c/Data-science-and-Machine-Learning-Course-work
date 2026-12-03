# Original group R analysis — execution copy

These three R scripts are direct extracts of the code cells from the supplied original R notebooks, in their original order. The statistical code has not been changed. No data or model artifacts are included. Keep the original notebooks and ML code.

## Before running R
Run 00_export_for_R.ipynb using the SAME Python environment and locked artifacts as the original ML notebooks. It must report agreement for all 12 AP values and export the private manifest and CSVs. Do not bypass assertions. Do not mix experimental runs.

## Working directory and dependencies
In RStudio, set the working directory to the project root, which must contain:

    statistical_analysis/private_exports/manifest.json
    statistical_analysis/private_exports/train.csv
    statistical_analysis/private_exports/test.csv
    models/outputs/test_metrics_all.csv

Keep validation.csv with the original private export, although the three scripts do not load it. On a case-sensitive system use the exact lowercase directory paths shown above. Place the three .R scripts in the root, or set the working directory to the root before sourcing them.

In the R console (once per environment):

    install.packages(c("jsonlite", "sandwich", "cluster"))

Then run individually, checking output before moving on:

    source("01_RQ1_statistical_association.R", echo = FALSE)
    source("02_RQ2_model_comparison.R", echo = FALSE)
    source("03_clustering_and_fairness.R", echo = FALSE)

Or use Rscript from the project root after installing R and packages.

Aggregate results are written to statistical_analysis/outputs/. Preserve the source-run provenance. Do not upload the private exports or model files to external services unless the data-handling restrictions in the original notebook have been reviewed and expressly authorised by your university/group. The original instruction is local-only. Do not commit private files to Git.

## Verification limits
Script extraction was checked against the original notebook code cells. No R runtime or saved locked joblib files were available in the review environment, so the scripts have not been execution-tested here. RQ1 can stop on a sparse/singular or unstable fit; investigate rather than disabling its checks. RQ2 uses independent random bootstrap draws in R and may have a slightly different CI from Python even with the same locked scores.
