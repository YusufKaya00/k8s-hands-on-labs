# FluxMesh v1.0 — Kubernetes Multi-Layer Troubleshooting Lab (Lab 46)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo
**FluxMesh v1.0**, üç namespace (`flux-edge`, `flux-core`, `flux-ops`) üzerinde çalışan ve tüm HTTP trafiğini doğrudan `ingress-nginx` (`fluxmesh.local`) üzerinden alan bir mikroservis platformudur. Son dağıtım sonrası birden fazla servis ve uç nokta yanıt vermemektedir.

Bu lab **kör modda (blind mode)** tasarlanmıştır. Bir sorunu çözdüğünde aynı zincirde altta yatan ikinci bir katman sorunu ortaya çıkabilir.

### Mimari
- `flux-edge`: `gateway-api` (`/pricing/quote` → `pricing-svc.flux-core`), `upload-api` (`/upload/check`)
- `flux-core`: `pricing-api`, `inventory-api` (`/inventory/items` → `stock-db`), `stock-db`
- `flux-ops`: `config-watcher`

### Kurulum
```bash
./setup.sh
```
Mevcut Kind kümesi üzerinde yalnızca Helm chart'ı yeniden kurmak için:
```bash
./setup.sh --skip-terraform
```

### Doğrulama
```bash
./check.sh
```
Takıldığın yerde ipuçları için:
```bash
./check.sh --hints
```

### Kurallar
- Güvenlik ve yönetişim nesnelerini (`NetworkPolicy`, `LimitRange`, `runAsNonRoot: true`) silerek veya devre dışı bırakarak geçmeye çalışma; `./check.sh` bunların aktif olduğunu doğrular.
- Labı ilk bozuk haline döndürmek için `./broken-manifests/setup-broken.sh` kullanabilirsin.

### Temizlik
```bash
./cleanup.sh
```

---

## 🇬🇧 English

### Scenario
**FluxMesh v1.0** is a microservices platform running across three namespaces (`flux-edge`, `flux-core`, `flux-ops`) with direct `ingress-nginx` routing (`fluxmesh.local`). Multiple endpoints and workloads are unhealthy after the latest deployment.

This lab is designed in **blind mode**. Fixing an initial failure may reveal a second underlying issue in the same chain.

### Architecture
- `flux-edge`: `gateway-api` (`/pricing/quote` → `pricing-svc.flux-core`), `upload-api` (`/upload/check`)
- `flux-core`: `pricing-api`, `inventory-api` (`/inventory/items` → `stock-db`), `stock-db`
- `flux-ops`: `config-watcher`

### Setup
```bash
./setup.sh
```
To re-deploy only the Helm chart on an existing cluster:
```bash
./setup.sh --skip-terraform
```

### Verification
```bash
./check.sh
```
For hints when stuck:
```bash
./check.sh --hints
```

### Rules
- Do not bypass checks by deleting or disabling governance/security controls (`NetworkPolicy`, `LimitRange`, `runAsNonRoot: true`); `./check.sh` enforces them.
- To reset the lab to its initial broken state, run `./broken-manifests/setup-broken.sh`.

### Cleanup
```bash
./cleanup.sh
```
