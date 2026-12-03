"""Shared configuration, data integrity checks, preprocessing and model utilities."""
from pathlib import Path
import hashlib, json, time, sys
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
import joblib
from IPython.display import display
from sklearn.compose import ColumnTransformer, TransformedTargetRegressor
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler
from sklearn.impute import SimpleImputer
from sklearn.metrics import (average_precision_score, roc_auc_score, precision_score,
    recall_score, f1_score, confusion_matrix, precision_recall_curve,
    ConfusionMatrixDisplay, mean_absolute_error, mean_squared_error)
from sklearn.model_selection import StratifiedGroupKFold
from sklearn.ensemble import RandomForestRegressor, RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.svm import LinearSVC

SEED = 42
JOBS = 2  # bounded parallelism; adjust for your machine
root = next((p for p in [Path.cwd(), *Path.cwd().parents] if
    any((p / d / 'processed/feature_contract.json').is_file() for d in ('Data', 'data'))), None)
if root is None:
    raise FileNotFoundError('Run cleaning/cleaning.ipynb and validation.ipynb first.')
def existing_folder(parent, names):
    # Resolve exact spelling, including on case-insensitive filesystems.
    matches = [p for p in parent.iterdir() if p.is_dir() and p.name in names]
    if len(matches) != 1:
        raise ValueError(f'Expected exactly one of {names} under {parent}')
    return matches[0]

DATA = existing_folder(root, ('Data', 'data')) / 'processed'
OUT = existing_folder(root, ('Models', 'models')) / 'outputs'
OUT.mkdir(parents=True, exist_ok=True)
contract = json.loads((DATA/'feature_contract.json').read_text())
report = json.loads((DATA/'validation_report.json').read_text())
if not report['passed']:
    raise ValueError('Data validation did not pass.')
def sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()
for name, expected in contract['output_sha256'].items():
    if sha(DATA/name) != expected:
        raise ValueError(f'{name} changed; rerun cleaning and validation.')
if sha(DATA.parent/'raw/diabetic_data.csv') != contract['source_sha256']:
    raise ValueError('Raw data changed; rerun cleaning and validation.')
CONTRACT_HASH = sha(DATA/'feature_contract.json')
TARGET = contract['target']
GROUP = contract['group']
CLINICAL = contract['clinical_features']
CARE = contract['observed_care_features']
DISC = contract['planned_discordance_features']
SETS = {'A':contract['feature_set_A'], 'B':contract['feature_set_B'],
        'C':contract['feature_set_C_planned']}
CATS = contract['clinical_categorical']
FORBIDDEN = {TARGET, GROUP, contract['id'], 'split', 'readmitted', *contract['audit_only']}
assert all(not FORBIDDEN.intersection(cols) for cols in SETS.values())

def load(name):
    d = pd.read_csv(DATA/f'{name}.csv', keep_default_na=False, na_values=['?', ''],
                   dtype={GROUP:str, contract['id']:str})
    for col in CATS:
        # Keep coded categories categorical, including admission ID codes.
        if col in ['admission_type_id', 'admission_source_id']:
            d[col] = pd.to_numeric(d[col], errors='raise').map(lambda x: str(int(x)) if pd.notna(x) else np.nan).astype(object)
        else:
            d[col] = d[col].map(lambda x: str(x) if pd.notna(x) else np.nan).astype(object)
    for col in contract['clinical_numeric'] + CARE:
        d[col] = pd.to_numeric(d[col], errors='raise').astype(float)
    assert set(d[TARGET]) == {0,1} and d[GROUP].notna().all()
    return d

def preprocess(cols):
    cat = [c for c in cols if c in CATS]
    num = [c for c in cols if c not in CATS]
    return ColumnTransformer([
        ('numeric', Pipeline([('impute', SimpleImputer(strategy='median', keep_empty_features=True)),
                              ('scale', StandardScaler())]), num),
        ('categorical', Pipeline([('impute', SimpleImputer(strategy='constant', fill_value='Missing')),
                                  ('encode', OneHotEncoder(handle_unknown='ignore', sparse_output=False))]), cat)
    ])

def score(model, X):
    if hasattr(model, 'predict_proba'):
        return model.predict_proba(X)[:, list(model.classes_).index(1)]
    return model.decision_function(X)  # SVM margins, not probabilities

def threshold_for_f1(y, s):
    p, r, t = precision_recall_curve(y, s)
    f = np.divide(2*p[:-1]*r[:-1], p[:-1]+r[:-1], out=np.zeros_like(t), where=(p[:-1]+r[:-1])>0)
    return float(t[np.argmax(f)])

def metrics(y, s, threshold):
    pred = (s >= threshold).astype(int)
    tn, fp, fn, tp = confusion_matrix(y, pred, labels=[0,1]).ravel()
    return dict(AP=average_precision_score(y,s), ROC_AUC=roc_auc_score(y,s),
                precision=precision_score(y,pred,zero_division=0), recall=recall_score(y,pred,zero_division=0),
                F1=f1_score(y,pred,zero_division=0), FNR=fn/(fn+tp),
                TN=int(tn), FP=int(fp), FN=int(fn), TP=int(tp), threshold=threshold)

def fit_family(name, candidates, train, val, feature_sets, target, preprocessor):
    rows, winners, trials = [], {}, []
    for label, cols in feature_sets.items():
        best = None
        for config, estimator in candidates():
            pipe = Pipeline([('preprocess', preprocessor(cols)), ('model', estimator)])
            start = time.perf_counter()
            pipe.fit(train[cols], train[target])
            elapsed = time.perf_counter()-start
            s = score(pipe, val[cols])
            ap = average_precision_score(val[target], s)
            trials.append(dict(model=name, feature_set=label, config=config, AP=ap, fit_seconds=elapsed))
            if best is None or ap > best['AP']:
                best = dict(AP=ap, config=config, pipeline=pipe, scores=s, fit_seconds=elapsed)
        t = threshold_for_f1(val[target], best['scores'])
        rows.append(dict(model=name, feature_set=label, config=best['config'], fit_seconds=best['fit_seconds'],
                         **metrics(val[target], best['scores'], t)))
        winners[(name,label)] = dict(pipeline=best['pipeline'], threshold=t, config=best['config'])
    return rows, winners, trials

print('Project:', root, '| Kernel:', sys.executable)
print('Data validation passed; held-out test is reserved until final evaluation.')
