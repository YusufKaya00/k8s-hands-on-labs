# NexusGrid v1.0 (Lab 45) — General Kubernetes & Networking Troubleshooting

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo Özeti
**NexusGrid v1.0**, üç namespace (`grid-web`, `grid-data`, `grid-ops`) üzerine kurulu çok katmanlı bir Kubernetes platformudur. Dış trafik doğrudan `ingress-nginx` üzerinden ilgili servislere yönlendirilir (`Ingress -> Service -> Pod`).

Bu labda genel Kubernetes objeleri ve ağ katmanına yayılmış **5 ayrı arıza zinciri** bulunur.

### Başlatma
```bash
cd troubleshoot/k8-troubleshoot-45
chmod +x setup.sh check.sh cleanup.sh broken-manifests/setup-broken.sh
./setup.sh
```

Mevcut bir kümede Terraform olmadan başlatmak için:
```bash
./setup.sh --skip-terraform
```

### Bildirilen Arıza Belirtileri (Triage Tickets)
- **Zincir 1 — `GET /orders/status` (`order-api` → `ledger-svc`):** Dışarıdan `Host: nexusgrid.local` ile yapılan istekler başarısız oluyor ve `ledger-svc` verisi alınamıyor.
- **Zincir 2 — `GET /catalog/items` (`catalog-api`):** Katalog endpoint'i dışarıdan hata (`503`/`502`) döndürüyor.
- **Zincir 3 — `GET /cache/ping` (`cache-proxy` → `cache-node`):** `grid-data` altındaki `cache-node-0` sağlıklı çalışmıyor ve `/cache/ping` isteği başarısız oluyor.
- **Zincir 4 — `report-sync` (`grid-ops`):** `report-sync` podu çalışmıyor ve `ConfigMap/sync-status` değeri `synced` olarak güncellenmiyor.
- **Zincir 5 — `node-inspector` (`grid-ops`):** `DaemonSet/node-inspector` kümedeki tüm düğümlere yerleşmiyor.

### Doğrulama ve Sıfırlama
```bash
./check.sh                            # Kör mod doğrulama (spoiler içermez)
./check.sh --hints                    # Yönlendirici ipuçları
./broken-manifests/setup-broken.sh    # İlk arızalı duruma sıfırla
./cleanup.sh                          # Kaynakları temizle
```

Tam kök neden analizi için [`SOLUTION.md`](./SOLUTION.md) dosyasına bakın.

---

## 🇬🇧 English

### Scenario Overview
**NexusGrid v1.0** is a multi-tier Kubernetes platform spanning three namespaces (`grid-web`, `grid-data`, `grid-ops`). External traffic is routed directly through `ingress-nginx` (`Ingress -> Service -> Pod`).

This lab contains **5 incident chains** covering core Kubernetes objects and cluster networking.

### Quick Start
```bash
cd troubleshoot/k8-troubleshoot-45
chmod +x setup.sh check.sh cleanup.sh broken-manifests/setup-broken.sh
./setup.sh
```

To deploy on an existing cluster without Terraform:
```bash
./setup.sh --skip-terraform
```

### Reported Symptoms (Triage Tickets)
- **Chain 1 — `GET /orders/status` (`order-api` → `ledger-svc`):** External requests with `Host: nexusgrid.local` fail and cannot retrieve ledger data.
- **Chain 2 — `GET /catalog/items` (`catalog-api`):** The catalog endpoint returns `503`/`502` externally.
- **Chain 3 — `GET /cache/ping` (`cache-proxy` → `cache-node`):** `cache-node-0` in `grid-data` fails to become ready and `/cache/ping` fails.
- **Chain 4 — `report-sync` (`grid-ops`):** `report-sync` cannot run and `ConfigMap/sync-status` never updates to `synced`.
- **Chain 5 — `node-inspector` (`grid-ops`):** `DaemonSet/node-inspector` is not scheduled on all cluster nodes.

### Verification & Reset
```bash
./check.sh                            # Blind mode check (zero-spoiler)
./check.sh --hints                    # Guided hints
./broken-manifests/setup-broken.sh    # Reset to initial broken state
./cleanup.sh                          # Destroy resources
```

See [`SOLUTION.md`](./SOLUTION.md) for the complete root-cause analysis.
