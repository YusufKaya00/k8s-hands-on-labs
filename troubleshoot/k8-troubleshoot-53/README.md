# k8-troubleshoot-53 — NovaRelay v1.0 (AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo
**NovaRelay v1.0**, Azure Kubernetes Service (AKS — `denmarkeast`) üzerinde çalışan çoklu namespace'li bir sipariş, dosya yükleme, telemetri ve politika denetim platformudur. Son dağıtımın ardından harici Ingress uç noktaları, servisler arası ağ akışları, depolama görevleri ve güvenlik denetimi beklenildiği gibi çalışmamaktadır.

### Mimari ve Trafik Akışı
```text
Client (Host: novarelay.local)
  │
  ├──► [ingress-nginx] ──► Ingress (orders-ingress) ──► orders-svc ──► orders-api (nr-edge, Egress NetPol)
  │                                                                       │
  │                                                                       ▼ (Cross-NS HTTP :8080)
  │                                                                pricing-svc ──► pricing-api (nr-core)
  │
  └──► [ingress-nginx] ──► Ingress (upload-ingress) ──► upload-svc ──► upload-api (nr-edge, 512KB POST + Secret)

Client (Direct LB IP)
  └──► [Azure LoadBalancer] ──► telemetry-lb-svc ──► telemetry-lb (nr-core)

Batch & Security
  ├──► nr-jobs: ledger-compactor (LimitRange + Azure Disk PVC)
  └──► nr-sec : policy-auditor (ServiceAccount auditor-sa + API Server denetimi)
```

### Hedefler & Beklenen Davranış
1. **Zincir 1 (`orders-api` → `pricing-svc`):** `GET http://<INGRESS_IP>/orders/quote` (`Host: novarelay.local`) isteği `200 OK` ve fiyat JSON'ını (`unitPrice`) döndürmelidir.
2. **Zincir 2 (`upload-api`):** `POST http://<INGRESS_IP>/upload/blob` (`Host: novarelay.local`, `512KB` gövde) isteği `200 OK` ve `acceptedBytes: 524288`, `tokenOk: true` döndürmelidir.
3. **Zincir 3 (`telemetry-lb` LoadBalancer):** `GET http://<TELEMETRY_LB_IP>/telemetry/status` isteği `200 OK` ve `healthy` döndürmelidir.
4. **Zincir 4 (`ledger-compactor`):** `nr-jobs` içindeki `compactor-pvc` `Bound` olmalı ve `ledger-compactor` podu loglarında `COMPACTOR_OK` üretmelidir (`jobs-limitrange` ve `runAsNonRoot: true` korunmalıdır).
5. **Zincir 5 (`policy-auditor` & Sıfırdan RBAC):** `nr-sec` içindeki `policy-auditor` podu loglarında `AUDIT_OK` üretmelidir.
   - **RBAC Gereksinimi (sıfırdan yazılacak):** `nr-sec` namespace'indeki `auditor-sa` ServiceAccount'u için:
     - `nr-core` namespace'inde `apps` API grubundaki `deployments` kaynağı üzerinde `get`, `list` yetkisi,
     - Küme genelinde `namespaces` kaynağı üzerinde `get`, `list` yetkisi tanımlanmalıdır.

### Kurallar
- `orders-egress-netpol` (`NetworkPolicy`) ve `jobs-limitrange` (`LimitRange`) objelerini silmeyin; doğru kuralı/kaynak limitlerini uygulayın.
- `runAsNonRoot: true` güvenlik politikasını kaldırmayın.

### Kullanım
```bash
./setup.sh                  # AKS + ingress-nginx + NovaRelay kurulumu
./check.sh                  # Durumu kontrol et (spoiler yok)
./check.sh --hints          # İpucu gerekirse
./broken-manifests/setup-broken.sh   # Başlangıç bozuk durumuna sıfırla
./cleanup.sh                # AKS kümesini temizle
```

---

## 🇬🇧 English

### Scenario
**NovaRelay v1.0** is a multi-namespace ordering, blob upload, telemetry, and policy-audit platform on Azure Kubernetes Service (AKS — `denmarkeast`). Following the latest release, Ingress routes, cross-namespace networking, storage compaction, and API auditing are failing.

### Targets & Expected Behavior
1. **Chain 1 (`orders-api` → `pricing-svc`):** `GET http://<INGRESS_IP>/orders/quote` (`Host: novarelay.local`) must return `200 OK` with `unitPrice`.
2. **Chain 2 (`upload-api`):** `POST http://<INGRESS_IP>/upload/blob` (`Host: novarelay.local`, `512KB` payload) must return `200 OK` with `acceptedBytes: 524288` and `tokenOk: true`.
3. **Chain 3 (`telemetry-lb` LoadBalancer):** `GET http://<TELEMETRY_LB_IP>/telemetry/status` must return `200 OK` with `healthy`.
4. **Chain 4 (`ledger-compactor`):** `compactor-pvc` in `nr-jobs` must be `Bound` and `ledger-compactor` must log `COMPACTOR_OK` (while keeping `jobs-limitrange` and `runAsNonRoot: true`).
5. **Chain 5 (`policy-auditor` & RBAC From Scratch):** `policy-auditor` in `nr-sec` must log `AUDIT_OK`.
   - **RBAC Requirement (write from scratch):** Grant `auditor-sa` (`nr-sec`):
     - `get`, `list` on `deployments` (`apiGroups: ["apps"]`) in `nr-core`,
     - `get`, `list` on `namespaces` (`apiGroups: [""]`) cluster-wide.

### Usage
```bash
./setup.sh                  # Provision AKS + ingress-nginx + NovaRelay
./check.sh                  # Verify platform health (blind mode)
./check.sh --hints          # Show hints if needed
./broken-manifests/setup-broken.sh   # Reset to initial broken state
./cleanup.sh                # Destroy AKS cluster
```
