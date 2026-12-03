# PulseGrid v1.0 — Kubernetes General Troubleshooting Lab (Lab 47)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo
**PulseGrid v1.0**, üç namespace (`pulse-edge`, `pulse-data`, `pulse-ops`) üzerinde çalışan ve dış trafiği doğrudan **Kubernetes Ingress (`ingress-nginx`)** üzerinden servislere ileten bir platformdur. Son dağıtım sonrasında platformun dört ana akışı da başarısız olmaktadır.

### Hedefler
1. `GET http://pulsegrid.local/orders/status` isteği `200 OK` ve `operational` JSON yanıtı dönmelidir.
2. `GET http://pulsegrid.local/reports/slow` isteği `200 OK` ve `ready` JSON yanıtı dönmelidir.
3. `GET http://pulsegrid.local/ledger/balance` isteği `pulse-data` içindeki `vault-svc` üzerinden `200 OK` ve bakiye bilgisini dönmelidir.
4. `pulse-ops` namespace'indeki `audit-sync` dağıtımı `2/2` Ready olmalı ve loglarında `SYNC_OK status=200` üretmelidir.
5. Güvenlik ve yönetişim kuralları (`readOnlyRootFilesystem`, `NetworkPolicy`, `ResourceQuota`, RBAC `Role`/`RoleBinding`) silinmeden korunmalıdır.

### Kurulum ve Doğrulama
```bash
./setup.sh                  # Cluster + Calico + ingress-nginx + PulseGrid kurulumu
./setup.sh --skip-terraform # Mevcut cluster üzerine sadece Helm kurulumu
./check.sh                  # Durum doğrulama (spoiler içermez)
./check.sh --hints          # İpuçlarıyla doğrulama
./broken-manifests/setup-broken.sh # Labı başlangıçtaki bozuk haline sıfırla
./cleanup.sh                # Cluster'ı sil
```

---

## 🇬🇧 English

### Scenario
**PulseGrid v1.0** runs across three namespaces (`pulse-edge`, `pulse-data`, `pulse-ops`) and routes external traffic directly through **Kubernetes Ingress (`ingress-nginx`)**. After the latest deployment, all four core platform workflows are failing.

### Objectives
1. `GET http://pulsegrid.local/orders/status` must return `200 OK` with an `operational` JSON payload.
2. `GET http://pulsegrid.local/reports/slow` must return `200 OK` with a `ready` JSON payload.
3. `GET http://pulsegrid.local/ledger/balance` must reach `vault-svc` in `pulse-data` and return `200 OK` with the balance payload.
4. `audit-sync` in `pulse-ops` must reach `2/2` Ready replicas and log `SYNC_OK status=200`.
5. Governance and security controls (`readOnlyRootFilesystem`, `NetworkPolicy`, `ResourceQuota`, RBAC `Role`/`RoleBinding`) must remain enforced rather than deleted.

### Setup & Verification
```bash
./setup.sh                  # Provision Kind + Calico + ingress-nginx + PulseGrid
./setup.sh --skip-terraform # Deploy Helm chart only onto existing cluster
./check.sh                  # Verify status (zero-spoiler)
./check.sh --hints          # Verify with hints
./broken-manifests/setup-broken.sh # Reset lab to initial broken state
./cleanup.sh                # Destroy Kind cluster
```
