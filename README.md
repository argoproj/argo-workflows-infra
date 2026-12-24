# argo-workflows-infra

Infrastructure for the Argo Workflows project: one Kubernetes cluster on Oracle Cloud (OKE), built with [OpenTofu](https://opentofu.org), with its apps installed by [Argo CD](https://argo-cd.readthedocs.io).

This repository is public. State, `terraform.tfvars` and `backend.hcl` are gitignored and must stay that way.

## Layout

| Path | Contents |
|---|---|
| `tofu/bootstrap/` | Compartment and the bucket that holds tofu state. Applied once. |
| `tofu/cluster/` | Network, OKE cluster, the `system` node pool and the DNS zone. |
| `argocd/install/` | Argo CD, which manages this directory itself. |
| `argocd/apps/<name>/` | One directory for each app in the cluster. |
| `argocd/components/` | Shared pieces that apps include. |

## The cluster

- Enhanced OKE cluster in `us-ashburn-1` with a public API endpoint. Access needs an OCI IAM token.
- VCN-native pod networking: pods get addresses from the VCN.
- Nodes and pods are in private subnets and reach the internet through a NAT gateway.
- The `system` node pool has one arm64 node in each availability domain, for cluster services. Anything that runs there needs an arm64 image.

| Subnet | CIDR |
|---|---|
| `api` | `10.0.0.0/28` |
| `lb` | `10.0.1.0/24` |
| `workers` | `10.0.4.0/22` |
| `pods` | `10.0.64.0/18` |

The CNI, endpoint placement, secrets encryption key and pod/service CIDRs can't be changed on a live cluster. `prevent_destroy` makes a plan that would replace the cluster fail.

## Setup for each operator

You need the tools in `shell.nix` (`nix-shell`, or `direnv allow`) and an OCI CLI `DEFAULT` profile in `~/.oci/config` with access to the tenancy.

1. Set the state passphrase. State and plan files are encrypted with it, and **state can't be read without it**, so don't change or delete it. It is in 1Password, in the Argo approvers' vault, as `tofu-state-passphrase`.

   ```sh
   read -rs TF_VAR_state_passphrase && export TF_VAR_state_passphrase
   ```

2. Create your own Customer Secret Key, which is OCI's credential for its S3-compatible API. This is separate from the shared passphrase. In the OCI console, open your user settings and choose *Customer secret keys*. Save it in `~/.oci/tofu-state-credentials` and `chmod 600` the file:

   ```ini
   [oci-tofu-state]
   aws_access_key_id = <access key>
   aws_secret_access_key = <secret key>
   ```

   The console shows the secret key once, when you generate it. The access key is a separate ID, not the name you gave the key. It is in the *Access key* column of the list, or:

   ```sh
   oci iam customer-secret-key list --user-id <your user OCID> --query 'data[].{name:"display-name",access_key:id}'
   ```

   The names say `aws` because OpenTofu's `s3` backend expects them. Nothing is sent to AWS.

3. In both `tofu/bootstrap` and `tofu/cluster`, copy `terraform.tfvars.example` to `terraform.tfvars` and `backend.hcl.example` to `backend.hcl`, and fill them in.

4. Initialise each root:

   ```sh
   tofu init -backend-config=backend.hcl
   ```

## First-time bootstrap

Only needed when the state bucket doesn't exist yet. State starts in a local file and then moves into the bucket. Do setup steps 1 and 2 first.

```sh
cd tofu/bootstrap
# Take the tenancy OCID from the OCI CLI config.
sed -n 's/^tenancy *= *\(.*[^ ]\) *$/tenancy_ocid = "\1"/p' ~/.oci/config > terraform.tfvars

# Use local state for the first apply.
printf 'terraform {\n  backend "local" {}\n}\n' > backend_override.tf
tofu init
tofu apply

# Move the state into the new bucket.
tofu output -raw backend_hcl > backend.hcl

# Configure the cluster root.
cp backend.hcl ../cluster/backend.hcl
echo "compartment_ocid = $(tofu output compartment_ocid)" > ../cluster/terraform.tfvars

rm backend_override.tf
tofu init -migrate-state -backend-config=backend.hcl
tofu plan                                      # should show no changes
```

A new Customer Secret Key or bucket takes several minutes to reach all of Oracle's servers. Until then, commands fail at random with `SignatureDoesNotMatch` or `NoSuchBucket`. Wait and retry; don't create another key.

Once `tofu plan` shows no changes, delete the local `terraform.tfstate*` files.

### Locking

State is locked during a plan or apply through `use_lockfile`. Oracle doesn't document support for the conditional writes this needs, but we tested it in December 2026 and a second operator is locked out as expected.

## Creating or changing the cluster

```sh
cd tofu/cluster
tofu plan -out=cluster.tfplan
tofu apply cluster.tfplan
```

Get a kubeconfig. It asks the OCI CLI for a short-lived token on each use, so it holds no credential itself.

```sh
tofu output -raw kubeconfig > ~/.kube/argo-workflows.yaml
export KUBECONFIG=~/.kube/argo-workflows.yaml
kubectl get nodes -o wide
```

## Argo CD

Install it on a new cluster with one command. `argocd/` must already be on `main`, because that is where Argo CD reads it from.

```sh
argocd/bootstrap.sh "$(kubectl config current-context)"
```

From then on Argo CD keeps itself and every app in step with `main`. To change Argo CD, change `argocd/install/`.

To add an app, add a directory to `argocd/apps/` containing manifests, a kustomization or a Helm chart. The `apps` ApplicationSet deploys it to a namespace with the same name as the directory. For an upstream chart, use a `Chart.yaml` that lists it as a dependency. Removing the directory deletes the app and its resources, but leaves the empty namespace.

The Argo CD UI isn't exposed, so use a port-forward and log in as `admin`:

```sh
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
kubectl -n argocd port-forward svc/argocd-server 8080:80   # http://localhost:8080
```

### GitHub webhooks

Argo CD polls this repo every three minutes. Two webhooks tell it about a push straight away:

| Payload URL | Effect |
|---|---|
| `https://github-argocd.wf.argoproj.io/api/webhook` | Refreshes existing apps. |
| `https://github-appset.wf.argoproj.io/api/webhook` | Adds and removes apps. |

Both send only push events, as `application/json`, and share one secret.

The secret isn't stored anywhere else, so there is nothing to look up. To roll it, or to set up a new cluster, generate a new one:

```sh
secret=$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')
kubectl -n argocd patch secret argocd-secret --patch-file /dev/stdin <<<"{\"stringData\":{\"webhook.github.secret\":\"$secret\"}}"
kubectl -n argocd rollout restart deployment argocd-server argocd-applicationset-controller
echo "$secret"
```

Then paste it into both [webhooks on GitHub](https://github.com/argoproj/argo-workflows-infra/settings/hooks).

## DNS, certificates and ingress

Hostnames live under `wf.argoproj.io`, a zone in OCI DNS. `argoproj.io` delegates it with an NS record listing the names in `tofu output dns_nameservers`. That record is managed in [argoproj-deployments](https://github.com/argoproj/argoproj-deployments/tree/master/infrastructure/terraform/gcp/network).

| App | Does |
|---|---|
| `envoy-gateway` | Serves traffic. All Gateways of class `public` share one load balancer. |
| `external-dns` | Creates DNS records for the hostnames in HTTPRoutes. |
| `cert-manager` | Gets certificates from Let's Encrypt over HTTP. |

There are no DNS credentials. external-dns uses its Kubernetes service account as its identity, which `tofu/cluster/dns.tf` allows to manage DNS. On a new cluster it needs its config once, because that contains identifiers we don't publish:

```sh
cd tofu/cluster
tofu output -raw external_dns_config |
  kubectl -n external-dns create secret generic external-dns-config --from-file=oci.yaml=/dev/stdin
```

To expose an app, give it a Gateway and an HTTPRoute. DNS and the certificate follow by themselves. HTTP is redirected to HTTPS.

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: example
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt   # letsencrypt-staging while testing
spec:
  gatewayClassName: public
  listeners:
  - name: https
    protocol: HTTPS
    port: 443
    hostname: example.wf.argoproj.io
    tls:
      certificateRefs:
      - name: example-tls
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: example
spec:
  parentRefs:
  - name: example
  hostnames:
  - example.wf.argoproj.io
  rules:
  - backendRefs:
    - name: example
      port: 80
```

## Workflows

Argo Workflows runs jobs, and every run is isolated from the cluster and from other runs. The UI isn't exposed, so use a port-forward:

```sh
kubectl -n argo-workflows port-forward svc/argo-workflows-server 2746:2746   # http://localhost:2746
```

Each job has its own namespace, made from `argocd/components/isolated-namespace`. In it:

- Only one run is live at a time. The next one waits.
- Nothing can connect to a run. A run can reach the internet, cluster DNS and the Kubernetes API, but nothing else private.
- Pods can't run as root or with extra privileges.
- Steps get no Kubernetes token. Only Argo's own containers do, and it can only report results.

Workflows are refused in any other namespace. To add a job, create `argocd/apps/<job>/kustomization.yaml` and put its manifests next to it:

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: <job>
components:
- ../../components/isolated-namespace
resources:
- workflowtemplate.yaml
```

Calico enforces the network rules. Oracle supports one Calico version for each Kubernetes version, listed in [its docs](https://docs.oracle.com/en-us/iaas/Content/ContEng/Tasks/contengsettingupcalico.htm), so upgrade them together.

### GitHub events

`argocd/apps/argo-events` receives GitHub pushes and PRs at `https://github-events.wf.argoproj.io/webhook` and puts them on its event bus. Sensors in the `argo-events` namespace can then act on them.

The [webhook on GitHub](https://github.com/argoproj/argo-workflows-infra/settings/hooks) sends push and pull request events as `application/json`. Its secret isn't stored anywhere else. To roll it, or to set up a new cluster, generate a new one and paste it into GitHub:

```sh
secret=$(od -An -N32 -tx1 /dev/urandom | tr -d ' \n')
kubectl -n argo-events create secret generic github-webhook --from-literal=secret="$secret" --dry-run=client -o yaml |
  kubectl apply -f -
kubectl -n argo-events rollout restart deployment -l eventsource-name=github
echo "$secret"
```

### PR checks

This repo holds only the wiring. A check runs an existing command from an existing image; if it needs logic of its own, that belongs in the repo being checked.

`argocd/apps/renovate-config` is the first. It validates `renovate.json` on PRs to this repo. A new check needs:

| What | Where |
|---|---|
| A namespace and WorkflowTemplate | `argocd/apps/<check>/`, using the `isolated-namespace` and `github-status` components |
| A sensor that starts it | `argocd/apps/argo-events/templates/<check>.yaml` |
| Permission to post its result | `.github/chainguard/<check>.sts.yaml` in the repo being checked |

[ci-github-notifier](https://github.com/crumbhole/ci-github-notifier) posts the result, in a separate pod. The check itself never has a GitHub token.

### Renovate

`argocd/apps/renovate` runs Renovate on this repo every hour, configured by `renovate.json`. It opens PRs and a dependency dashboard issue, and merges nothing. To run it now:

```sh
kubectl -n renovate create -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: renovate-
spec:
  workflowTemplateRef:
    name: renovate
EOF
```

There is no GitHub credential to manage. The workflow swaps its Kubernetes token for a one-hour GitHub token through [octo-sts](https://github.com/octo-sts/app), and `.github/chainguard/renovate.sts.yaml` decides who may do that. A new cluster needs its own `issuer` in that file.

## Upgrading Kubernetes

OKE upgrades one minor version at a time. List the versions this cluster can move to:

```sh
oci ce cluster get --cluster-id "$(tofu output -raw cluster_ocid)" \
  --query 'data."available-kubernetes-upgrades"'
```

List the node images for a version:

```sh
oci ce node-pool-options get --node-pool-option-id all \
  --query 'data.sources[]."source-name"' | grep aarch64 | grep OKE-1.37.1
```

Set `kubernetes_version` and `system_node_image_name` together in `tofu/cluster/variables.tf` and apply. The control plane upgrades first, then the `system` nodes are drained and replaced one at a time.
