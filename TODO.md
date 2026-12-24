# TODO

The goal is to run Renovate as a workflow on this cluster, and then to start moving GitHub Actions here.

Every workflow run is isolated from the cluster and from other runs. A namespace never holds more than one live run.

## Done

- [x] OKE cluster on Arm nodes
- [x] Argo CD, managing itself
- [x] Envoy Gateway, external-dns, cert-manager
- [x] GitHub webhooks for Argo CD

## Get Renovate running

- [x] Public identity endpoint for the cluster
- [x] octo-sts app installed on this repo
- [x] Swap a cluster token for a GitHub token
- [x] Calico, to enforce network policies
- [x] Argo Workflows
- [x] Isolated namespaces for workflow runs
- [x] Protect `main`
- [x] Renovate, hourly, on this repo
- [x] Merge a Renovate PR and see Argo CD roll it out

## Before moving any GitHub Action

- [ ] Karpenter, for nodes that scale with load, including x86
- [ ] A fresh namespace for each run, for jobs that run in parallel
- [x] Argo Events, receiving GitHub webhooks
- [ ] Start workflows from pushes and PRs
- [ ] Results back on the PR
- [ ] Public UI with login
- [ ] Logs and artifacts in Object Storage, split by run
- [ ] A secret store
- [ ] Alerts when scheduled runs fail
- [ ] Rules for fork PRs
- [ ] Choose the first Actions to move
