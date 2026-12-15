# k8-troubleshoot-55 — OrionGate v1.0 (AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo
**OrionGate v1.0**, Azure Kubernetes Service (AKS — `denmarkeast`) üzerinde çalışan çoklu namespace'li bir ödeme-fiyatlandırma (checkout/pricing), webhook işleme, harici akış (stream), defter sıkıştırma (ledger sync) ve uyumluluk gözlem platformudur. Son sürüm dağıtımının ardından Ingress uç noktaları, çapraz namespace servis trafiği, harici Azure LoadBalancer erişimi, kalıcı depolamalı işçi ve uyumluluk gözlemcisi beklenildiği gibi çalışmamaktadır.

### Mimari ve Trafik Akışı
```text
Client (Host: oriongate.local)
  └──► [ingress-nginx] ──► Ingress (checkout-ingress) ──► checkout-svc ──► checkout-api (og-edge)
                                                                              │
                                                                              ▼ (ExternalName DNS :8080)
                                                                       pricing-alias (og-edge)
                                                                              │
                                                                              ▼ (Cross-NS Ingress NetPol)
                                                                       pricing-svc ──► pricing-api (og-core)

Client (Host: hooks.oriongate.local)
  └──► [ingress-nginx] ──► Ingress (webhook-ingress)  ──► webhook-svc  ──► webhook-api (og-edge)

Client (Direct LB IP)
  └──► [Azure LoadBalancer] ──► stream-lb-svc ──► stream-lb (og-core)

Jobs & Ops
  ├──► og-jobs: ledger-sync         (LimitRange + Azure Disk PVC + Non-Root SecurityContext)
  └──► og-ops : compliance-watcher  (ResourceQuota + InitContainer + ServiceAccount watcher-sa)
```

### Hedefler & Beklenen Davranış
1. **Zincir 1 (`checkout-api` → `pricing-alias` → `pricing-svc`):** `GET http://<INGRESS_IP>/checkout/quote` (`Host: oriongate.local`) isteği `200 OK` ve `"service": "checkout-api"`, `"totalCents": 4950` içeren JSON döndürmelidir.
2. **Zincir 2 (`webhook-api`):** `GET http://<INGRESS_IP>/webhook/status` (`Host: hooks.oriongate.local`) isteği düz HTTP üzerinden `200 OK` ve `"ruleset": "loaded"`, `"status": "active"` içeren JSON döndürmelidir.
3. **Zincir 3 (`stream-lb` LoadBalancer):** `GET http://<STREAM_LB_IP>/stream/health` isteği harici istemciden `200 OK` ve `"service": "stream-lb"`, `"status": "streaming"` döndürmelidir.
4. **Zincir 4 (`ledger-sync`):** `og-jobs` içindeki `ledger-pvc` `Bound` olmalı ve `ledger-sync` podu loglarında `LEDGER_SYNC_OK` üretmelidir (`jobs-limitrange` ve `runAsNonRoot: true` korunmalıdır).
5. **Zincir 5 (`compliance-watcher` & Sıfırdan RBAC):** `og-ops` içindeki `compliance-watcher` podu loglarında `WATCHER_OK` üretmelidir (`ops-quota` korunmalıdır).
   - **RBAC Gereksinimi (sıfırdan yazılacak):** `og-ops` namespace'indeki `watcher-sa` ServiceAccount'u için en az yetki prensibiyle:
     - `og-edge` namespace'inde `networking.k8s.io` API grubundaki `ingresses` kaynağı ile `apps` API grubundaki `deployments` kaynağı üzerinde `get`, `list` yetkisi,
     - Küme genelinde `networking.k8s.io` API grubundaki `ingressclasses` kaynağı üzerinde `get`, `list` yetkisi tanımlanmalıdır.

### Kurallar
- `pricing-ingress-netpol` (`NetworkPolicy`), `jobs-limitrange` (`LimitRange`) ve `ops-quota` (`ResourceQuota`) objelerini silmeyin; `pricing-ingress-netpol` üzerindeki `ingress.from` kısıtlamasını kaldırmayın.
- `ledger-sync` üzerindeki `runAsNonRoot: true` güvenlik ayarını kaldırmayın.
- `watcher-sa` için `cluster-admin` gibi aşırı geniş yetkiler yerine yalnızca yukarıdaki en az yetki kurallarını tanımlayın.

### Kullanım
```bash
./setup.sh                           # AKS + ingress-nginx + OrionGate kurulumu
./setup.sh --skip-terraform          # Mevcut AKS kümesine yalnızca Helm kurulumu
./check.sh                           # Durumu kontrol et (spoiler yok)
./check.sh --hints                   # İpucu gerekirse
./broken-manifests/setup-broken.sh   # Başlangıç bozuk durumuna sıfırla
./cleanup.sh                         # AKS kümesini temizle
```

---

## 🇬🇧 English

### Scenario
**OrionGate v1.0** is a multi-namespace checkout/pricing, webhook processing, external streaming, ledger compaction, and compliance-watcher platform on Azure Kubernetes Service (AKS — `denmarkeast`). Following the latest release, Ingress endpoints, cross-namespace service routing, external Azure LoadBalancer traffic, persistent batch compaction, and API compliance checks are failing.

### Targets & Expected Behavior
1. **Chain 1 (`checkout-api` → `pricing-alias` → `pricing-svc`):** `GET http://<INGRESS_IP>/checkout/quote` (`Host: oriongate.local`) must return `200 OK` with `"service": "checkout-api"` and `"totalCents": 4950`.
2. **Chain 2 (`webhook-api`):** `GET http://<INGRESS_IP>/webhook/status` (`Host: hooks.oriongate.local`) must return `200 OK` over HTTP with `"ruleset": "loaded"` and `"status": "active"`.
3. **Chain 3 (`stream-lb` LoadBalancer):** `GET http://<STREAM_LB_IP>/stream/health` must return `200 OK` with `"service": "stream-lb"` and `"status": "streaming"` from an external client.
4. **Chain 4 (`ledger-sync`):** `ledger-pvc` in `og-jobs` must be `Bound` and `ledger-sync` must log `LEDGER_SYNC_OK` (while keeping `jobs-limitrange` and `runAsNonRoot: true`).
5. **Chain 5 (`compliance-watcher` & RBAC From Scratch):** `compliance-watcher` in `og-ops` must log `WATCHER_OK` (while keeping `ops-quota`).
   - **RBAC Requirement (write from scratch):** Grant `watcher-sa` (`og-ops`) least-privilege access:
     - `get`, `list` on `ingresses` (`apiGroups: ["networking.k8s.io"]`) and `deployments` (`apiGroups: ["apps"]`) in `og-edge`,
     - `get`, `list` on `ingressclasses` (`apiGroups: ["networking.k8s.io"]`) cluster-wide.

### Rules
- Do not delete `pricing-ingress-netpol` (`NetworkPolicy`), `jobs-limitrange` (`LimitRange`), or `ops-quota` (`ResourceQuota`), and keep restricted `ingress.from` selectors on `pricing-ingress-netpol`.
- Keep `runAsNonRoot: true` on `ledger-sync`.
- Follow least-privilege RBAC for `watcher-sa` (do not grant `cluster-admin` or wildcard permissions).

### Usage
```bash
./setup.sh                           # Provision AKS + ingress-nginx + OrionGate
./setup.sh --skip-terraform          # Deploy Helm chart only to existing AKS cluster
./check.sh                           # Verify platform health (blind mode)
./check.sh --hints                   # Show hints if needed
./broken-manifests/setup-broken.sh   # Reset to initial broken state
./cleanup.sh                         # Destroy AKS cluster
```
