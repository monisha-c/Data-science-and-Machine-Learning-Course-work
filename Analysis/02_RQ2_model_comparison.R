# 02 — RQ2: Paired statistical evaluation of predictive improvement
# **RQ2:** Do discordance features improve readmission prediction beyond 
# conventional clinical and observed-care variables?

# Compare feature sets B and C on exactly the same held-out encounters.
#  The primary classifier family was selected on validation Set B AP and
#   locked before test evaluation. Use average precision (AP, 
#   stepwise precision-recall summary) as the primary metric. 
#   All other model families and threshold metrics are secondary 
#   descriptive comparisons. No test tuning.


# Presentation: 1. Verify AP; 2. B/C metrics; 3. Confusion matrices; 4. Paired errors; 5. Patient bootstrap.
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


weighted_ap <- function(y,s,w=rep(1,length(y))) {
  keep <- w>0; y <- y[keep]; s <- s[keep]; w <- w[keep]
  if (!length(y) || sum(w*y)==0 || sum(w*(1-y))==0) return(NA_real_)
  idx <- order(s,decreasing=TRUE); y <- y[idx]; s <- s[idx]; w <- w[idx]
  end <- c(which(diff(s)!=0),length(s))
  tp <- cumsum(w*y)[end]; total <- cumsum(w)[end]
  sum(diff(c(0,tp))/sum(w*y) * tp/total)
}
metric <- function(y,s,pred) {
  tp <- sum(y==1 & pred==1); tn <- sum(y==0 & pred==0)
  fp <- sum(y==0 & pred==1); fn <- sum(y==1 & pred==0)
  precision <- if (tp+fp>0) tp/(tp+fp) else 0
  recall <- tp/(tp+fn)
  c(AP=weighted_ap(y,s),precision=precision,recall=recall,
    F1=if (precision+recall>0) 2*precision*recall/(precision+recall) else 0,
    FNR=fn/(tp+fn),FPR=fp/(fp+tn),TP=tp,TN=tn,FP=fp,FN=fn)
}
m <- meta$models
results <- do.call(rbind,lapply(seq_len(nrow(m)),function(i) {
  data.frame(model=m$model[i],feature_set=m$feature_set[i],
             as.list(metric(y,test[[m$score[i]]],test[[m$prediction[i]]])))
}))
print(results); write.csv(results,file.path(output,"rq2_all_metrics.csv"),row.names=FALSE)
py <- read.csv(file.path(models_dir,"test_metrics_all.csv"))
check <- merge(results,py,by=c("model","feature_set"),suffixes=c("_R","_Python"))
stopifnot(nrow(check)==12,max(abs(check$AP_R-check$AP_Python))<1e-8)
cat("All AP values match Python. No-skill AP:",mean(y),"\n")

ap <- xtabs(AP~feature_set+model,data=results)
plot_ap <- function() {
  old <- par(mar=c(7,4,3,1)); on.exit(par(old))
  barplot(ap,beside=TRUE,las=2,col=c("grey65","steelblue","darkorange"),
          ylab="Average precision",main="Held-out AP by feature set",ylim=c(0,max(ap,mean(y))*1.2))
  abline(h=mean(y),lty=2); legend("topright",legend=rownames(ap),fill=c("grey65","steelblue","darkorange"),bty="n")
}
save_and_show("rq2_AP_comparison.png", plot_ap, width=1500, height=900, res=140)
comparison <- data.frame(model=colnames(ap),AP_A=ap["A",],AP_B=ap["B",],AP_C=ap["C",],delta_C_B=ap["C",]-ap["B",],row.names=NULL)
print(comparison); write.csv(comparison,file.path(output,"rq2_feature_comparison.csv"),row.names=FALSE)

primary <- meta$primary_family
pick <- function(label) {
  row <- m[m$model==primary & m$feature_set==label,]
  stopifnot(nrow(row)==1); row
}
b <- test[[pick("B")$score]]; cscore <- test[[pick("C")$score]]
# Primary threshold-dependent evaluation and paired errors (no test tuning).
pb <- test[[pick("B")$prediction]]; pc <- test[[pick("C")$prediction]]
stopifnot(all(pb %in% 0:1),all(pc %in% 0:1))
primary_metrics <- results[results$model==primary & results$feature_set %in% c("B","C"),]
print(primary_metrics)
write.csv(primary_metrics,file.path(output,"rq2_primary_metrics.csv"),row.names=FALSE)
plot_confusion <- function() {
  old <- par(mfrow=c(1,2),mar=c(5,5,4,1)); on.exit(par(old), add=TRUE)
  for (label in c("B","C")) {
    pred <- if (label=="B") pb else pc
    cm <- table(factor(y,levels=0:1),factor(pred,levels=0:1))
    plot.new(); plot.window(xlim=c(0,2),ylim=c(0,2),asp=1)
    for (i in 1:2) for (j in 1:2) {
      rect(j-1,2-i,j,3-i,col=if(i==j) "lightblue" else "mistyrose",border="white")
      text(j-.5,2.5-i,format(cm[i,j],big.mark=","),cex=1.4)
    }
    axis(1,at=c(.5,1.5),labels=c("Negative","Positive"),tick=FALSE)
    axis(2,at=c(.5,1.5),labels=c("Positive","Negative"),tick=FALSE,las=1)
    title(main=paste(primary,"Set",label),xlab="Predicted",ylab="Actual")
  }
}
save_and_show("rq2_confusion_B_C.png", plot_confusion, width=2100, height=1000, res=250)
transition <- function(i,label) {
  cb <- pb[i]==y[i]; cc <- pc[i]==y[i]
  data.frame(outcome=label,category=c("Both correct","Both incorrect","Corrected by C","New error in C"),
             encounters=c(sum(cb & cc),sum(!cb & !cc),sum(!cb & cc),sum(cb & !cc)))
}
paired <- rbind(transition(rep(TRUE,length(y)),"All"),transition(y==0,"No early readmission"),transition(y==1,"Early readmission"))
print(paired); write.csv(paired,file.path(output,"rq2_paired_errors.csv"),row.names=FALSE)

cluster <- match(test$patient_cluster,unique(test$patient_cluster)); n <- max(cluster)
set.seed(42); B <- 1000L
boot <- replicate(B,{
  counts <- tabulate(sample.int(n,n,replace=TRUE),nbins=n); w <- counts[cluster]
  weighted_ap(y,cscore,w)-weighted_ap(y,b,w)
})
boot <- boot[is.finite(boot)]
if (length(boot)<.95*B) stop("Too many invalid bootstrap replicates; inspect cohort.")
ci <- quantile(boot,c(.025,.975),names=FALSE)
primary_result <- data.frame(model=primary,AP_B=weighted_ap(y,b),AP_C=weighted_ap(y,cscore),
  delta_AP=weighted_ap(y,cscore)-weighted_ap(y,b),CI_low=ci[1],CI_high=ci[2],replicates=length(boot))
print(primary_result); write.csv(primary_result,file.path(output,"rq2_primary_bootstrap.csv"),row.names=FALSE)
plot_bootstrap <- function() {
  hist(boot,breaks=35,main="Paired patient bootstrap: AP(C) - AP(B)",xlab="AP difference",col="steelblue"); abline(v=0,lty=2)
}
save_and_show("rq2_bootstrap.png", plot_bootstrap, width=1200, height=800, res=140)

# Compact confidence interval for the paper.
plot_bootstrap_ci <- function() {
  plot(primary_result$delta_AP,1,xlim=range(c(0,ci,primary_result$delta_AP)),ylim=c(.5,1.5),yaxt="n",ylab="",xlab="AP(C) - AP(B)",pch=19,main="Paired patient bootstrap: 95% CI")
  abline(v=0,lty=2); segments(ci[1],1,ci[2],1,lwd=2); points(primary_result$delta_AP,1,pch=19)
}
save_and_show("rq2_bootstrap_ci.png", plot_bootstrap_ci, width=1800, height=800, res=250)
