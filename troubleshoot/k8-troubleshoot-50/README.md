# k8-troubleshoot-50 — NovaPay v1.0 (AKS)

## 🇹🇷 Türkçe

**NovaPay v1.0**, Azure Kubernetes Service (AKS — `denmarkeast`) üzerinde 4 namespace (`np-edge`, `np-payments`, `np-ledger`, `np-ops`) boyunca çalışan bir ödeme platformudur. Platformda **5 zincir (10 kök neden)** boyunca hem ağ/bulut katmanı hem de Kubernetes kaynakları bozulmuştur.

### Kurulum ve Doğrulama
```bash
./setup.sh          # AKS cluster + ingress-nginx + NovaPay kurulumu
./check.sh          # Blind-mode sağlık kontrolü (ipucu yok)
./check.sh --hints  # Takılırsan ipuçlarını göster
./broken-manifests/setup-broken.sh  # Labı ilk bozuk haline sıfırla
./cleanup.sh        # AKS ve Resource Group temizliği
```

### Hedefler
1. `http://novapay.local/checkout/status` (Direct Ingress) sağlıklı yanıt vermeli.
2. `webhook-relay-svc` (Azure LoadBalancer) dış IP üzerinden sağlıklı yanıt vermeli.
3. `http://novapay.local/pay/health` isteği `payment-api` → `fraud-svc` (cross-namespace) çağrısını tamamlayıp `"fraud": "allow"` dönmeli.
4. `settlement-worker` (`np-ledger`) hem geçici durum dosyasını hem Azure Disk kalıcı hacmini yazıp `SETTLEMENT_OK` loglamalı (`readOnlyRootFilesystem: true` korunarak).
5. `quota-reporter` (`np-ops`) `ops-limitrange` sınırları içinde çalışıp `REPORTER_OK` loglamalı.

---

## 🇬🇧 English

**NovaPay v1.0** is a payment platform running on Azure Kubernetes Service (AKS — `denmarkeast`) across 4 namespaces (`np-edge`, `np-payments`, `np-ledger`, `np-ops`). Five cascading incident chains (**10 root causes**: 5 network/cloud + 5 core Kubernetes objects) are broken.

### Setup & Verification
```bash
./setup.sh          # Provision AKS cluster + ingress-nginx + NovaPay
./check.sh          # Blind-mode health check (zero spoilers)
./check.sh --hints  # Show hints if stuck
./broken-manifests/setup-broken.sh  # Reset lab to initial broken state
./cleanup.sh        # Destroy AKS cluster and Azure Resource Group
```

### Goals
1. `http://novapay.local/checkout/status` (Direct Ingress) returns healthy JSON.
2. `webhook-relay-svc` (Azure LoadBalancer) responds healthy on its external IP.
3. `http://novapay.local/pay/health` completes `payment-api` → `fraud-svc` cross-namespace call with `"fraud": "allow"`.
4. `settlement-worker` (`np-ledger`) logs `SETTLEMENT_OK` while keeping `readOnlyRootFilesystem: true`.
5. `quota-reporter` (`np-ops`) logs `REPORTER_OK` while keeping `ops-limitrange` enforced.
