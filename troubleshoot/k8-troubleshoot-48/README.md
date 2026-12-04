# StratoFlow v1.0 (Lab 48) — Kubernetes Troubleshooting Warm-Up

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo
**StratoFlow v1.0**, üç namespace (`strato-edge`, `strato-core`, `strato-ops`) üzerinde çalışan ve doğrudan Kubernetes `Ingress -> Service -> Pod` mimarisiyle dışarıya açılan bir mikroservis platformudur. Son sürüm dağıtımının ardından tüm ana uç noktalar ve iç metrik toplayıcı hata vermektedir.

> **Blind Mode:** Bu README ve varsayılan `./check.sh` çıktısı kök neden ipucu içermez. İpucu için `./check.sh --hints`, tam kök neden analizi için [SOLUTION.md](./SOLUTION.md) dosyasına bakabilirsiniz.

### Mimari ve Hedef Uç Noktalar
- **Domain:** `stratoflow.local` (Ingress üzerinden `http://127.0.0.1` + `Host: stratoflow.local`)
- **Zincir 1 (`strato-edge`):** `GET /checkout/items` → `checkout-api`
- **Zincir 2 (`strato-edge`):** `GET /billing/summary` → `billing-api`
- **Zincir 3 (`strato-core`):** `GET /stream/latest` → `stream-api` → `cache-store`
- **Zincir 4 (`strato-ops`):** `metrics-collector` (kalıcı depolama + Kubernetes API erişimi)

### Kurulum ve Doğrulama
```bash
./setup.sh                  # Kind kümesi (Terraform) + Calico + ingress-nginx + StratoFlow
./setup.sh --skip-terraform # Mevcut küme üzerinde yalnız Helm dağıtımı
./check.sh                  # Durum kontrolü (spoiler yok)
./check.sh --hints          # Aşamalı ipuçları
./cleanup.sh                # Kümeyi temizle
```

### Labı Sıfırlama
```bash
./broken-manifests/setup-broken.sh
```

---

## 🇬🇧 English

### Scenario
**StratoFlow v1.0** is a microservices platform spanning three namespaces (`strato-edge`, `strato-core`, `strato-ops`) exposed via direct Kubernetes `Ingress -> Service -> Pod` routing. Following the latest release, all primary endpoints and the internal metrics collector are failing.

> **Blind Mode:** This README and default `./check.sh` output contain zero spoilers. Run `./check.sh --hints` for progressive hints or consult [SOLUTION.md](./SOLUTION.md) for the full RCA.

### Architecture & Target Endpoints
- **Domain:** `stratoflow.local` (`http://127.0.0.1` with `Host: stratoflow.local`)
- **Chain 1 (`strato-edge`):** `GET /checkout/items` → `checkout-api`
- **Chain 2 (`strato-edge`):** `GET /billing/summary` → `billing-api`
- **Chain 3 (`strato-core`):** `GET /stream/latest` → `stream-api` → `cache-store`
- **Chain 4 (`strato-ops`):** `metrics-collector` (persistent storage + Kubernetes API access)

### Setup & Verification
```bash
./setup.sh                  # Kind cluster (Terraform) + Calico + ingress-nginx + StratoFlow
./setup.sh --skip-terraform # Redeploy Helm release on existing cluster
./check.sh                  # Zero-spoiler verification
./check.sh --hints          # Progressive hints
./cleanup.sh                # Destroy Kind cluster
```

### Reset Lab
```bash
./broken-manifests/setup-broken.sh
```
