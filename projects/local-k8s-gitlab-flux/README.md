# Local Kubernetes with Vagrant & Kubespray, Managed by FluxCD (FluxCD ile Yönetilen Lokal Kubernetes)

> **[🇹🇷 Türkçe](#-türkçe) | [🇬🇧 English](#-english)**

---

<a id="-türkçe"></a>
## 🇹🇷 Türkçe

[`local-k8s-gitlab`](../local-k8s-gitlab/README.md) projesinin devamı olan ikinci yerel küme. İlk projede pipeline kümeye `kubectl apply` ile **iter** (push). Burada **FluxCD** istenen durumu Git'ten **çeker** (pull) ve kümeyi ona uydurur.

### Topoloji (`vm-02/Vagrantfile`)

| VM | IP | Görev |
| :--- | :--- | :--- |
| `ansible-ctrl` | `192.168.56.20` | Kubespray'in çalıştığı ayrı kontrol makinesi |
| `master-1` | `192.168.56.21` | Kubernetes control plane |
| `worker-1`, `worker-2` | `192.168.56.22`–`.23` | İş yükleri |
| `gitlab-runner` | `192.168.56.24` | CI job'ları için ayrılmış makine |

### Akış

```text
Git push → GitRepository (1 dk'da bir çeker) → Kustomization (10 dk'da bir uzlaştırır, prune açık)
         → HelmRepository + HelmRelease → gitlab-agent (gitlab-agent namespace'i)
```

- `clusters/vm02/flux-system/` — `flux bootstrap` çıktısı: Flux controller'ları (`gotk-components.yaml`) ve kaynak tanımı (`gotk-sync.yaml`). Flux kendini de Git'ten yönetir.
- `clusters/vm02/gitlab-helm-repository.yaml` — `https://charts.gitlab.io` chart deposu
- `clusters/vm02/gitlab-agent-helm-release.yaml` — GitLab Agent'ı kuran `HelmRelease`

### Kurulum

```bash
# 1. VM'leri aç
cd vm-02 && vagrant up

# 2. Kubespray ile kümeyi kur (ansible-ctrl üzerinden), sonra Flux'ı Git deposuna bağla
flux bootstrap gitlab --token-auth \
  --owner=<gitlab-grubu> --repository=<depo> --branch=main \
  --path=projects/local-k8s-gitlab-flux/clusters/vm02

# 3. Durumu izle
flux get all -A
```

> `gitlab-agent-token` Secret'ı Git'te değildir. `HelmRelease` onu adıyla bekler; `gitlab-agent` namespace'inde elle oluşturulmalıdır.

---

<a id="-english"></a>
## 🇬🇧 English

The second local cluster, a follow-up to [`local-k8s-gitlab`](../local-k8s-gitlab/README.md). In the first project the pipeline **pushes** to the cluster with `kubectl apply`. Here **FluxCD** **pulls** the desired state from Git and reconciles the cluster to match it.

### Topology (`vm-02/Vagrantfile`)

| VM | IP | Role |
| :--- | :--- | :--- |
| `ansible-ctrl` | `192.168.56.20` | Dedicated control machine that runs Kubespray |
| `master-1` | `192.168.56.21` | Kubernetes control plane |
| `worker-1`, `worker-2` | `192.168.56.22`–`.23` | Workloads |
| `gitlab-runner` | `192.168.56.24` | Machine reserved for CI jobs |

### Flow

```text
Git push → GitRepository (pulled every 1m) → Kustomization (reconciled every 10m, prune on)
         → HelmRepository + HelmRelease → gitlab-agent (gitlab-agent namespace)
```

- `clusters/vm02/flux-system/` — `flux bootstrap` output: the Flux controllers (`gotk-components.yaml`) and the source definition (`gotk-sync.yaml`). Flux manages itself from Git too.
- `clusters/vm02/gitlab-helm-repository.yaml` — the `https://charts.gitlab.io` chart repository
- `clusters/vm02/gitlab-agent-helm-release.yaml` — the `HelmRelease` that installs the GitLab Agent

### Setup

```bash
# 1. Start the VMs
cd vm-02 && vagrant up

# 2. Build the cluster with Kubespray (from ansible-ctrl), then connect Flux to the Git repository
flux bootstrap gitlab --token-auth \
  --owner=<gitlab-group> --repository=<repo> --branch=main \
  --path=projects/local-k8s-gitlab-flux/clusters/vm02

# 3. Watch the state
flux get all -A
```

> The `gitlab-agent-token` Secret is not in Git. The `HelmRelease` expects it by name, so create it by hand in the `gitlab-agent` namespace.
