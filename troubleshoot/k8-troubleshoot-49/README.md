# k8-troubleshoot-49 — CloudMesh v1.0 (AKS Cloud & Core Objects Incident)

## 🇹🇷 Türkçe

### Senaryo
**CloudMesh v1.0**, Azure Kubernetes Service (**AKS — `denmarkeast`**) üzerinde çalışan 4 namespace'li (`cm-edge`, `cm-core`, `cm-data`, `cm-ops`) bir platformdur.
Son dağıtımdan sonra hem dış erişim (Ingress ve dedicated Azure LoadBalancer) hem de dahili servisler, disk yazma ve cluster denetim işleri çalışmıyor.

### Hedefler
1. `http://<INGRESS_LB_IP>/edge` (`Host: cloudmesh.local`) -> `HTTP 200`
2. `http://<GATEWAY_LB_IP>/` (dedicated Azure LoadBalancer) -> `HTTP 200` ve pod `Ready`
3. `http://<INGRESS_LB_IP>/orders` (`Host: cloudmesh.local`) -> `HTTP 200` (upstream `ledger-svc` yanıtı ile)
4. `cm-data/audit-writer` PVC'si `Bound` olmalı ve `/var/lib/audit/status.txt` dosyasına `OK:WRITTEN` yazmalı
5. `cm-ops/cluster-auditor` API Server'dan node listesini okuyup `/tmp/audit_status.txt` dosyasına `OK:200` yazmalı
6. Güvenlik/kota/NetworkPolicy/LoadBalancer kuralları silinmeden korunmalı

### Komutlar
```bash
./setup.sh          # AKS cluster + ingress-nginx + CloudMesh kurulumu
./check.sh          # Sıfır-spoiler doğrulama
./check.sh --hints  # İpuçları ile doğrulama
./cleanup.sh        # AKS ve Resource Group temizliği (maliyet durdurma)
```

---

## 🇬🇧 English

### Scenario
**CloudMesh v1.0** is a 4-namespace platform (`cm-edge`, `cm-core`, `cm-data`, `cm-ops`) running on Azure Kubernetes Service (**AKS — `denmarkeast`**).
After the latest release, public ingress, dedicated Azure LoadBalancer traffic, east-west service communication, persistent disk writes, and cluster auditing are all failing.

### Objectives
1. `http://<INGRESS_LB_IP>/edge` (`Host: cloudmesh.local`) -> `HTTP 200`
2. `http://<GATEWAY_LB_IP>/` (dedicated Azure LoadBalancer) -> `HTTP 200` and pod `Ready`
3. `http://<INGRESS_LB_IP>/orders` (`Host: cloudmesh.local`) -> `HTTP 200` (with upstream `ledger-svc` payload)
4. `cm-data/audit-writer` PVC must be `Bound` and write `OK:WRITTEN` to `/var/lib/audit/status.txt`
5. `cm-ops/cluster-auditor` must query `/api/v1/nodes` and write `OK:200` to `/tmp/audit_status.txt`
6. Governance controls (NetworkPolicies, ResourceQuota, SecurityContext, `externalTrafficPolicy: Local`) must remain intact.
