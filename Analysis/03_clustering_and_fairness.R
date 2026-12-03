# 03 — Supporting analysis: K-means and demographic error audit
# Supporting analyses only; neither creates a third research question.
#  Cluster the four signed standardised discordance dimensions, 
#  without the readmission label. Fit clusters on training OOF 
#  residuals and transfer the fixed centres to held-out patients. 
#  Demographic audit uses frozen B and C predictions from the primary family. 
#  Do not infer treatment quality or discrimination from unadjusted differences.

# Shared verified inputs (works from project root or Analysis folder).
base <- normalizePath(getwd(), winslash="/", mustWork=TRUE)
repeat {
  candidates <- file.path(base,c("Analysis","analysis"),"analysis_utils.R")
  found <- candidates[file.exists(candidates)]
  if (length(found)) break
  if (dirname(base)==base) stop("Cannot locate Analysis/analysis_utils.R")
  base <- dirname(base)
}
source(found[1],local=TRUE)

# Plot output: save the PNG, then redraw on the interactive graphics device.
# In Posit Cloud / RStudio, use the Plots pane arrows to revisit earlier charts.
# Set options(com747.show_plots = FALSE) before source() for file-only runs.
save_and_show <- function(filename, draw, width, height, res) {
  stopifnot(is.function(draw))
  save_png <- function() {
    grDevices::png(file.path(output, filename), width=width, height=height, res=res)
    device <- grDevices::dev.cur()
    on.exit(grDevices::dev.off(which=device), add=TRUE)
    draw()
  }
  save_png()
  if (isTRUE(getOption("com747.show_plots", interactive()))) {
    draw()
  }
  invisible(file.path(output, filename))
}


x <- as.matrix(train[meta$discordance]); xt <- as.matrix(test[meta$discordance])
set.seed(42)
km <- kmeans(x,centers=3,nstart=20,iter.max=100)
if (km$ifault!=0) warning("K-means reported a convergence issue; inspect before interpreting.")
centres <- as.data.frame(km$centers); centres$cluster <- seq_len(nrow(centres)); centres$training_n <- km$size
print(centres); write.csv(centres,file.path(output,"cluster_centres.csv"),row.names=FALSE)
distances <- sapply(seq_len(nrow(km$centers)),function(k) rowSums(sweep(xt,2,km$centers[k,],"-")^2))
assignment <- max.col(-distances,ties.method="first")
cluster_summary <- do.call(rbind,lapply(seq_len(nrow(km$centers)),function(k) {
  i <- assignment==k
  data.frame(cluster=k,encounters=sum(i),patients=length(unique(test$patient_cluster[i])),
             readmission_rate=if (any(i)) mean(y[i]) else NA_real_)
}))
print(cluster_summary); write.csv(cluster_summary,file.path(output,"cluster_test_summary.csv"),row.names=FALSE)
plot_centres <- function() {
  old <- par(mar=c(8,4,3,1)); on.exit(par(old))
  matplot(t(km$centers),type="b",pch=1:3,lty=1:3,xaxt="n",xlab="",ylab="Mean signed residual / SD",main="Training cluster profiles")
  axis(1,at=seq_along(meta$discordance),labels=sub("discordance_","",meta$discordance),las=2,cex.axis=.8)
  abline(h=0,lty=2); legend("topright",legend=paste("Cluster",1:3),col=1:3,pch=1:3,lty=1:3,bty="n")
}
save_and_show("cluster_profiles.png", plot_centres, width=1300, height=900, res=140)

m <- meta$models; rows <- list()
for (label in c("B","C")) {
  row <- m[m$model==meta$primary_family & m$feature_set==label,]
  stopifnot(nrow(row)==1)
  pred <- test[[row$prediction]]
  for (v in c("age","gender","race")) {
    grp <- as.character(test[[v]]); grp[is.na(grp)] <- "Missing"
    for (g in sort(unique(grp))) {
      i <- grp==g; pos <- sum(y[i]==1); neg <- sum(y[i]==0); patients <- length(unique(test$patient_cluster[i]))
      keep <- min(pos,neg,patients)>=20
      rows[[length(rows)+1L]] <- data.frame(feature_set=label,attribute=v,group=g,
        status=if (keep) "Reported" else "Suppressed",encounters=if (keep) sum(i) else NA_integer_,
        positive_n=if (keep) pos else NA_integer_,negative_n=if (keep) neg else NA_integer_,
        patients=if (keep) patients else NA_integer_,
        recall=if (keep) sum(pred[i]==1 & y[i]==1)/pos else NA_real_,
        FNR=if (keep) sum(pred[i]==0 & y[i]==1)/pos else NA_real_,
        FPR=if (keep) sum(pred[i]==1 & y[i]==0)/neg else NA_real_)
    }
  }
}
audit <- do.call(rbind,rows); print(audit)
write.csv(audit,file.path(output,"demographic_error_audit_R.csv"),row.names=FALSE)
gaps <- do.call(rbind,lapply(c("B","C"),function(label) do.call(rbind,lapply(c("age","gender","race"),function(v) {
  f <- audit$FNR[audit$feature_set==label & audit$attribute==v & audit$status=="Reported"]
  data.frame(feature_set=label,attribute=v,reported_groups=length(f),FNR_gap=if (length(f)>=2) diff(range(f)) else NA_real_)
}))))
print(gaps); write.csv(gaps,file.path(output,"demographic_FNR_gaps.csv"),row.names=FALSE)

# Supporting training-only cluster quality sensitivity (fixed primary k=3).
if (!requireNamespace("cluster",quietly=TRUE)) stop("Install cluster")
set.seed(42); ii <- sample.int(nrow(x),min(2000,nrow(x)))
d <- dist(x[ii,])
quality <- do.call(rbind,lapply(2:6,function(k) {
  set.seed(42)
  f <- if(k==3) km else kmeans(x,centers=k,nstart=20,iter.max=100)
  labels <- f$cluster[ii]
  data.frame(k=k,mean_silhouette=if(length(unique(labels))>1) mean(cluster::silhouette(labels,d)[,3]) else NA_real_)
}))
print(quality); write.csv(quality,file.path(output,"cluster_silhouette.csv"),row.names=FALSE)

# Aggregate subgroup gap chart (suppressed groups excluded).
plot_fnr_gaps <- function() {
  gap_matrix <- matrix(NA_real_,nrow=2,ncol=3,dimnames=list(c("B","C"),c("age","gender","race")))
  # Preserve missing gap estimates rather than depicting them as zero.
  for (i in seq_len(nrow(gaps))) gap_matrix[gaps$feature_set[i],gaps$attribute[i]] <- gaps$FNR_gap[i]
  if (any(is.finite(gap_matrix))) {
   barplot(100*gap_matrix,beside=TRUE,col=c("steelblue","darkorange"),ylab="FNR gap (percentage points)",legend.text=rownames(gap_matrix),args.legend=list(x="topright"),ylim=c(0,max(1,100*gap_matrix,na.rm=TRUE)*1.25))
  } else {plot.new(); title("No reportable subgroup gaps")}
}
save_and_show("demographic_FNR_gaps.png", plot_fnr_gaps, width=1800, height=1100, res=250)
