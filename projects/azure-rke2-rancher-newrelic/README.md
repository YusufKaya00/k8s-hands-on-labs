# Azure RKE2 + Rancher + New Relic + CI/CD Lab Projesi

> **[🇹🇷 Türkçe](#-türkçe) | [🇬🇧 English](#-english)**

<a id="-türkçe"></a>
## 🇹🇷 Türkçe

Azure for Students (6 vCPU / 3 Public IP) kotasina %100 uyumlu, Terraform + Ansible ile kurulan 2 dugumlu RKE2 kumesi, Rancher Dashboard, ornek Web uygulamasi ve New Relic (Infrastructure + Logs + APM) pratik ortami.

## Mimari Ozeti

| Sunucu | Azure Boyutu | vCPU / RAM / Disk | Subnet & NSG | Gorevi |
| :--- | :--- | :--- | :--- | :--- |
| `vm-master` | `Standard_B2s_v2` | 2 vCPU / 8 GB / 40 GB | `snet-master` (`10.40.1.0/24`) | RKE2 Control Plane, etcd, cert-manager, Rancher |
| `vm-worker` | `Standard_B2s` | 2 vCPU / 4 GB / 30 GB | `snet-worker` (`10.40.2.0/24`) | `demo-web` uygulamasi + New Relic ajanlari |

- **Toplam Kota:** 4 / 6 vCPU, 2 / 3 Public IP (NAT Gateway ve Azure LB maliyeti yok).

---

## Faz 0: Azure Portal Cloud Gorevleri (Arayuzden Kendin Yap)

1. **FinOps — Butce Alarmi:** Portal -> `Cost Management` -> `Budgets` -> `+ Add` (Aylik $30-$50 limit, %50 ve %80 e-posta uyarisi).
2. **Remote State (Opsiyonel):** Portal -> `Storage accounts` -> `rg-tfstate-shared` icinde `LRS` bir Storage Account ve `tfstate` adinda private container ac. `terraform/main.tf` icindeki `backend "azurerm"` satirlarini ac.
3. **Auto-Shutdown (Terraform sonrasi):** `vm-master` ve `vm-worker` -> `Operations` -> `Auto-shutdown` acik (or. her gece `23:30 UTC+3`).
4. **NSG Hardening (Terraform sonrasi):** `nsg-master` icinde `Allow-SSH` ve `Allow-K8s-API` kaynak IP'sini `My IP address` olarak daralt.
5. **Container Registry (Faz 2 CI icin):** Portal -> `Container registries` -> `Basic` SKU bir ACR ac, `Access keys` altindan Admin user acip GitHub Secrets'a ekle.

---

## Faz 1: Altyapi ve RKE2 + Rancher Kurulumu

### 1. Terraform ile VM ve Agi Kur
```bash
cd terraform
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)

terraform init
terraform plan
terraform apply -auto-approve
```

### 2. Ansible Baglantisini Test Et ve Kumeyi Kur
```bash
cd ../ansible
ansible all -m ping

# Tum kurulumu calistir (Prep -> RKE2 -> Rancher -> Day-1 Web App)
ansible-playbook playbook.yml
```

*(Istersen etiketlerle parca parca da kosabilirsin: `--tags prep`, `--tags rke2`, `--tags rancher`, `--tags app`)*

### 3. Yerel `kubectl` ve Rancher Kontrolu
```bash
cd ..
export KUBECONFIG=$PWD/kubeconfig.yaml
kubectl get nodes -o wide
kubectl get pods -A
```

---

## Faz 2: New Relic Kurulumu (100 GB/ay Free Tier)

1. https://newrelic.com uzerinden ucretsiz hesap ac.
2. Sag ust profil -> **API keys** -> `INGEST - LICENSE` tipindeki key'i kopyala.
3. Ansible ile `nri-bundle` (Kubernetes metrikleri, pod olaylari ve container loglari) kur:
```bash
cd ansible
ansible-playbook playbook.yml --tags newrelic -e "newrelic_license_key=SENIN_INGEST_KEYIN"
```
4. New Relic panelinde **Kubernetes** ve **Logs** bolumlerinde verilerin geldigini gor.
5. `curl http://app.<WORKER_IP>.nip.io/api/slow` ve `/api/error` adreslerine birkac kez istek atip loglari ve gecikmeyi gozlemle.

---

## Kredi Koruma: Gun Sonu Durdur / Ertesi Gun Baslat

VM'leri silmeden saatlik ucreti durdurmak icin:
```bash
# Durdur (Deallocate — VM ucreti durur)
az vm deallocate --resource-group rg-rke2nr --name vm-master --no-wait
az vm deallocate --resource-group rg-rke2nr --name vm-worker --no-wait

# Tekrar baslat
az vm start --resource-group rg-rke2nr --name vm-master --no-wait
az vm start --resource-group rg-rke2nr --name vm-worker --no-wait
```

Isin tamamen bittiginde tum kaynaklari temizlemek icin:
```bash
cd terraform && terraform destroy -auto-approve
```

---

<a id="-english"></a>
## 🇬🇧 English

A 2-node RKE2 Kubernetes cluster on Azure provisioned with **Terraform + Ansible**, designed to fit 100% within the **Azure for Students** quota (4/6 vCPUs, 2/3 Public IPs), featuring **Rancher Dashboard**, a sample web workload (`demo-web`), and **New Relic** (`nri-bundle` for Infrastructure, Logs, and APM).

### Architecture Summary
| Node | Azure VM Size | vCPU / RAM / Disk | Subnet & NSG | Role |
| :--- | :--- | :--- | :--- | :--- |
| `vm-master` | `Standard_B2s_v2` | 2 vCPU / 8 GB / 40 GB | `snet-master` (`10.40.1.0/24`) | RKE2 Control Plane, etcd, cert-manager, Rancher |
| `vm-worker` | `Standard_B2s` | 2 vCPU / 4 GB / 30 GB | `snet-worker` (`10.40.2.0/24`) | `demo-web` workload + New Relic agents |

### Quick Start
1. **Provision infrastructure:** `cd terraform && terraform init && terraform apply`
2. **Bootstrap RKE2, Rancher & `demo-web`:** `cd ansible && ansible-playbook playbook.yml`
3. **Install New Relic (`nri-bundle`):**
   ```bash
   ansible-playbook playbook.yml --tags newrelic -e "newrelic_license_key=YOUR_INGEST_KEY"
   ```
4. **Generate telemetry & observe:** Hit `http://app.<WORKER_IP>.nip.io/api/slow` and `/api/error`, then inspect metrics and logs in New Relic.
5. **Save credits / Cleanup:** Deallocate VMs with `az vm deallocate` when idle, or destroy everything with `cd terraform && terraform destroy -auto-approve`.
