# StratoPulse v1.0 (Lab 44) — Multi-Layer Cascading Incident Triage

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo Özeti

**StratoPulse v1.0**, üç namespace (`pulse-edge`, `pulse-core`, `pulse-jobs`) üzerine kurulu çok katmanlı bir mikroservis platformudur. Trafik doğrudan `ingress-nginx` üzerinden `pulse-edge` servislerine ulaşır (`Ingress -> Service -> Pod`).

Bu labda **5 zincirleme olay (10 kök neden)** bulunur: bir bileşendeki ilk engeli çözdüğünüzde alttaki ikinci hata görünür hale gelir.

### Başlatma

```bash
cd troubleshoot/k8-troubleshoot-44
chmod +x setup.sh check.sh cleanup.sh broken-manifests/setup-broken.sh
./setup.sh
```

Mevcut bir kümede Terraform olmadan başlatmak için:

```bash
./setup.sh --skip-terraform
```

### Bildirilen Arıza Belirtileri (Triage Tickets)

1. **Zincir 1 — `GET /checkout/pay` (`checkout-web` → `fraud-engine`):**
   - Dışarıdan gelen ödeme istekleri `504` / `502` hataları döndürüyor.
2. **Zincir 2 — `GET /session/check` (`session-api` → `session-store`):**
   - `pulse-core` altındaki `session-store` podu başlamıyor ve oturum doğrulama isteği başarısız oluyor.
3. **Zincir 3 — `audit-archiver` (`pulse-jobs`):**
   - `audit-archiver` deployment'ı pod açamıyor ve `ConfigMap/audit-marker` durumu `archived` değerine güncellenmiyor.
4. **Zincir 4 — `GET /search/query/items` (`search-api`):**
   - `search-api` podları kararlı kalamıyor ve `/search/query/items` endpoint'i dışarıdan erişilemiyor.
5. **Zincir 5 — `telemetry-agent` (`pulse-jobs` → `pulse-core`):**
   - `DaemonSet/telemetry-agent` tüm node'lara yerleşmiyor ve `collector-svc` bağlantısı başarısız oluyor.

### Doğrulama ve Sıfırlama

```bash
./check.sh                            # Kör mod kontrolü (spoiler içermez)
./check.sh --hints                    # Yönlendirici ipuçları
./broken-manifests/setup-broken.sh    # İlk arızalı duruma sıfırla
./cleanup.sh                          # Kaynakları temizle
```

> Tam kök neden analizi için [SOLUTION.md](./SOLUTION.md) dosyasına bakın.

---

## 🇬🇧 English

### Scenario Overview

**StratoPulse v1.0** spans three namespaces (`pulse-edge`, `pulse-core`, `pulse-jobs`) with direct `Ingress -> Service -> Pod` routing via `ingress-nginx`.

The environment contains **5 cascading two-layer incident chains (10 root causes total)**: fixing the surface issue in a chain reveals a second underlying fault.

### Setup

```bash
cd troubleshoot/k8-troubleshoot-44
chmod +x setup.sh check.sh cleanup.sh broken-manifests/setup-broken.sh
./setup.sh
# Or without Terraform on an existing cluster:
./setup.sh --skip-terraform
```

### Incident Tickets

1. **Chain 1 (`GET /checkout/pay`):** Requests fail with upstream timeout / gateway errors between `checkout-web` and `fraud-engine`.
2. **Chain 2 (`GET /session/check`):** `session-store` fails to initialize in `pulse-core`, and session validation fails.
3. **Chain 3 (`audit-archiver` in `pulse-jobs`):** `audit-archiver` fails to schedule and `ConfigMap/audit-marker` never reaches `archived`.
4. **Chain 4 (`GET /search/query/items`):** `search-api` pods restart repeatedly and `/search/query/items` fails externally.
5. **Chain 5 (`telemetry-agent` DaemonSet):** `telemetry-agent` does not schedule on all nodes and fails to reach `collector-svc` in `pulse-core`.

### Verification & Reset

```bash
./check.sh
./check.sh --hints
./broken-manifests/setup-broken.sh
./cleanup.sh
```

> Full root-cause analysis is in [SOLUTION.md](./SOLUTION.md).
