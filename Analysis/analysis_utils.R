# Shared input setup (run from the project or statistical_analysis folder).
for (pkg in c("jsonlite", "digest")) if (!requireNamespace(pkg, quietly=TRUE)) stop(paste("Install",pkg))
root <- normalizePath(getwd(), winslash="/", mustWork=TRUE)
while (!file.exists(file.path(root,"statistical_analysis/private_exports/manifest.json"))) {
  parent <- dirname(root)
  if (identical(parent,root)) stop("Run 00_export_for_R.ipynb first.")
  root <- parent
}
input <- file.path(root,"statistical_analysis/private_exports")
output <- file.path(root,"statistical_analysis/outputs")
dir.create(output,recursive=TRUE,showWarnings=FALSE)
meta <- jsonlite::fromJSON(file.path(input,"manifest.json"))
models_dir <- if (dir.exists(file.path(root,"Models/outputs"))) file.path(root,"Models/outputs") else file.path(root,"models/outputs")
lock <- jsonlite::fromJSON(file.path(models_dir,"evaluation_lock.json"))
for (key in c("contract_hash","model_hash","discordance_hash","primary_family")) stopifnot(identical(meta[[key]],lock[[key]]))
for (name in c("train.csv","validation.csv","test.csv")) {
  stopifnot(identical(digest::digest(file.path(input,name),algo="sha256",file=TRUE),meta$export_sha256[[name]]))
}
stopifnot(identical(digest::digest(file.path(models_dir,"locked_classifiers.joblib"),algo="sha256",file=TRUE),lock$model_hash),
          identical(digest::digest(file.path(models_dir,"discordance_bundle.joblib"),algo="sha256",file=TRUE),lock$discordance_hash))
writeLines(capture.output(sessionInfo()),file.path(output,"R_session_info.txt"))
read_split <- function(name) {
  d <- read.csv(file.path(input,paste0(name,".csv")), na.strings=c(""), check.names=FALSE,
                stringsAsFactors=FALSE)
  stopifnot(nrow(d)==meta$rows[[name]], all(d[[meta$target]] %in% c(0,1)),
            !anyNA(d$patient_cluster), all(is.finite(as.matrix(d[meta$discordance]))))
  d
}
train <- read_split("train")
test <- read_split("test")
y <- test[[meta$target]]
stopifnot(length(unique(y))==2)
cat("Training encounters:", nrow(train), "| Test encounters:",nrow(test),"\n")

