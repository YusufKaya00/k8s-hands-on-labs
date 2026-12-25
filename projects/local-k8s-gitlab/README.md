# Local Kubernetes with Vagrant & Kubespray + Self-Hosted GitLab Runner & Agent CI/CD (Lokal Kubernetes Kurulumu)

> **[🇹🇷 Türkçe](#-türkçe) | [🇬🇧 English](#-english)**

---

<a id="-türkçe"></a>
## 🇹🇷 Türkçe

Vagrant + VirtualBox üzerinde statik IP'li çok düğümlü **Kubernetes `v1.34.11`** kümesinin **Kubespray** ile kurulumu, ayrı bir VM'de **Ansible** ile self-hosted **GitLab Runner (`shell` executor)** yapılandırması ve **GitLab Kubernetes Agent (`agentk`)** üzerinden dışarıya port açmadan uçtan uca CI/CD dağıtımı.

- **Detaylı Adım Adım Rehber (Medium — Türkçe):**  
  [Vagrant + Kubespray ile Lokal Kubernetes Kurulumu ve Self-Hosted GitLab Runner + Agent CI/CD](https://yusufkaya00.medium.com/vagrant-kubespray-ile-lokal-kubernetes-kurulumu-ve-self-hosted-gitlab-runner-agent-ci-cd-f1b1367a9337)
- **Step-by-Step Guide (Medium — English):**  
  [Local Kubernetes with Vagrant & Kubespray + Self-Hosted GitLab Runner & Agent CI/CD](https://yusufkaya00.medium.com/local-kubernetes-with-vagrant-kubespray-self-hosted-gitlab-runner-agent-ci-cd-002a571034a4)

### Klasör Yapısı
- `vm-01/` — `Vagrantfile`: 3 master (`192.168.56.10–.12`) + 4 worker (`.15–.18`) + `gitlab-runner` (`.13`) tanımlı. Kaynak tasarrufu için 1 master + 2 worker'a indirildi; yalnız bu makineleri açmak için: `vagrant up master-1 worker-1 worker-2 gitlab-runner`
- `kubespray/` — Yalnız commit referansıdır (`v2.32.0`), klonlayınca boş gelir; [kubespray](https://github.com/kubernetes-sigs/kubespray) deposunu buraya ayrıca klonla. Python `.venv` ile envanter ve `k8s-cluster.yml` (`kube_version: 1.34.11`, `kubeconfig_localhost: true`)
- `ansible/` — `gitlab-runner` (`shell` executor) + `kubectl` binary kurulum playbook'u
- `k8s/` — CI/CD uçtan uca test manifesti (`test.yaml`)
- `.gitlab-ci.yml` — `local-shell` runner + `agentk` context ile otomatik `kubectl apply` pipeline'ı

---

<a id="-english"></a>
## 🇬🇧 English

Hands-on local **Kubernetes `v1.34.11`** cluster provisioned with **Vagrant + VirtualBox + Kubespray**, paired with a dedicated **Ansible-managed Self-Hosted GitLab Runner (`shell` executor)** and **GitLab Kubernetes Agent (`agentk`)** for zero-inbound-port CI/CD deployments.

- **Step-by-Step Guide (Medium — English):**  
  [Local Kubernetes with Vagrant & Kubespray + Self-Hosted GitLab Runner & Agent CI/CD](https://yusufkaya00.medium.com/local-kubernetes-with-vagrant-kubespray-self-hosted-gitlab-runner-agent-ci-cd-002a571034a4)
- **Detaylı Rehber (Medium — Türkçe):**  
  [Vagrant + Kubespray ile Lokal Kubernetes Kurulumu ve Self-Hosted GitLab Runner + Agent CI/CD](https://yusufkaya00.medium.com/vagrant-kubespray-ile-lokal-kubernetes-kurulumu-ve-self-hosted-gitlab-runner-agent-ci-cd-f1b1367a9337)

### Directory Layout
- `vm-01/` — Multi-machine `Vagrantfile` (`linked_clone = true`) defining 3 masters (`192.168.56.10–.12`), 4 workers (`.15–.18`) and `gitlab-runner` (`.13`). Scaled down to 1 master + 2 workers to save resources; to start only those: `vagrant up master-1 worker-1 worker-2 gitlab-runner`
- `kubespray/` — Commit reference only (`v2.32.0`), empty after a clone; clone [kubespray](https://github.com/kubernetes-sigs/kubespray) here yourself. Holds the inventory and `k8s-cluster.yml` (`kube_version: 1.34.11`, `kubeconfig_localhost: true`)
- `ansible/` — Ansible playbook installing `gitlab-runner` (`shell` executor) and `kubectl` binary
- `k8s/` — Sample Kubernetes manifest (`test.yaml`) for end-to-end pipeline verification
- `.gitlab-ci.yml` — GitLab CI pipeline deploying via `local-shell` runner and `agentk` context
