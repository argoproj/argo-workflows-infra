#!/usr/bin/env bash
# Installs Argo CD, which then manages itself and everything in argocd/apps.
# Only needed for a new cluster. Safe to run again.
set -euo pipefail

if [ $# -ne 1 ]; then
  echo "usage: $0 <kube-context>" >&2
  exit 1
fi
context=$1
install=$(dirname "$(readlink -f "$0")")/install

# Apply as Argo CD's own field manager, so that it can later remove fields
# that are dropped from git.
apply() {
  kubectl --context "$context" apply --server-side --force-conflicts \
    --field-manager=argocd-controller "$@"
}

# The CRDs must exist before anything that uses them can be applied.
version=$(sed -n 's|.*argo-cd/manifests/cluster-install?ref=||p' "$install/kustomization.yaml")
apply -k "https://github.com/argoproj/argo-cd/manifests/crds?ref=$version"
kubectl --context "$context" wait --for=condition=Established --timeout=60s \
  crd/applications.argoproj.io crd/applicationsets.argoproj.io crd/appprojects.argoproj.io

apply -k "$install"
