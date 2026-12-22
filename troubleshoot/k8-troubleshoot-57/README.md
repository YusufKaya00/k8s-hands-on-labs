# ValkyrMesh v1.0 — Kubernetes Troubleshooting Lab (`k8-troubleshoot-57`)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo Özeti
**ValkyrMesh v1.0**, Azure Kubernetes Service (AKS — `denmarkeast`) üzerinde çalışan dört namespace'li (`vm-edge`, `vm-core`, `vm-data`, `vm-ops`) bir platformdur. Yeni dağıtım sonrasında hem doğrudan `Ingress` ve **Gateway API** uç noktaları hem de arka plan veri ve denetim iş yükleri hatalı durumdadır.

### Mimari & Beklenen Davranış
1. **Chain 1 (`vm-edge` → `vm-core`):** `GET http://<INGRESS_IP>/api/compute` (`Host: valkyrmesh.local`) isteği `edge-router` üzerinden `compute-svc` / `compute-engine` servisine ulaşıp canlı hesaplama sonucunu (`"result": 9410`) dönmelidir.
2. **Chain 2 (`vm-edge`):** `GET http://<INGRESS_IP>/api/token` (`Host: valkyrmesh.local`) isteği `token-gateway` üzerinden imzalı yanıt (`"signedBy": "signer-sidecar"`, `"valid": true`) dönmelidir.
3. **Chain 3 (`vm-edge` → `vm-core` — Gateway API):** `valkyr-gw` (`Gateway`) üzerinden `GET http://<GW_IP>/billing/status` (`Host: gw.valkyrmesh.local`) isteği `vm-core/billing-svc` arka ucuna ulaşıp `"status": "active"` dönmelidir.
4. **Chain 4 (`vm-data`):** `quorum-node` StatefulSet'i `2/2 Ready` durumuna gelmeli; `feed-sync` podu çalışarak hem `legacy-feed-svc` (`records: 42`) hem de `quorum-node-0` / `quorum-node-1` üyelerini doğrulayıp loglara `DATA_CHAIN_OK` basmalıdır.
5. **Chain 5 (`vm-ops` & Sıfırdan RBAC):** `mesh-auditor` (`auditor-sa`) podu çalışmalı ve en az yetki ilkesiyle (least-privilege RBAC) sıfırdan verilecek şu izinlerle loglara `AUDITOR_OK` basmalıdır:
   - `vm-edge` namespace'i içinde yalnızca `gateways` ve `httproutes` (`gateway.networking.k8s.io`) kaynaklarında `get`, `list`.
   - `vm-data` namespace'i içinde yalnızca `endpointslices` (`discovery.k8s.io`) kaynağında `get`, `list`.
   - Küme genelinde yalnızca `gatewayclasses` (`gateway.networking.k8s.io`) kaynağında `get`, `list`.

### Kurallar (Zero-Cheat)
- `edge-egress-netpol` (`vm-edge`) kaynağını **silmeyin** ve kısıtlı `egress.to` kurallarını koruyun.
- `compute-engine` (`vm-core`) üzerindeki `podAntiAffinity` kuralını **kaldırmayın**.
- `signer-sidecar` konteynerini `token-gateway` içinde `initContainers` altında native sidecar olarak **koruyun**.
- `billing-route` (`vm-edge`) ve `allow-edge-to-billing` `ReferenceGrant` (`vm-core`) çapraz-namespace Gateway API yapısını **koruyun**.
- `legacy-feed-svc` (`vm-data`) servisini selector'sız **bırakın** (trafik manuel `EndpointSlice` üzerinden yönlenmelidir).
- `vm-data` namespace'indeki `pod-security.kubernetes.io/enforce=restricted` etiketini **kaldırmayın**.
- `require-ops-governance` `ValidatingAdmissionPolicy` ve `require-ops-governance-binding` kaynaklarını **silmeyin**.
- `auditor-sa` için `cluster-admin` veya geniş yetki yerine yalnızca yukarıda istenen en az yetki (least-privilege) RBAC kurallarını sıfırdan yazın.

### Kullanım
```bash
./setup.sh                           # AKS + ingress-nginx + Envoy Gateway + ValkyrMesh kurulumu
./check.sh                           # Blind-mode sağlık kontrolü (spoiler yok)
./check.sh --hints                   # İhtiyaç halinde ipuçları
./broken-manifests/setup-broken.sh   # İlk bozuk duruma sıfırla
./cleanup.sh                         # AKS kümesini Terraform ile sil
```

---

## 🇬🇧 English

### Scenario Overview
**ValkyrMesh v1.0** is a multi-namespace (`vm-edge`, `vm-core`, `vm-data`, `vm-ops`) platform deployed on Azure Kubernetes Service (AKS — `denmarkeast`). Following a release, direct `Ingress`, **Gateway API**, data-plane, and governance/audit workloads are failing.

### Architecture & Expected Behavior
1. **Chain 1 (`vm-edge` → `vm-core`):** `GET http://<INGRESS_IP>/api/compute` (`Host: valkyrmesh.local`) must flow through `edge-router` to `compute-svc` / `compute-engine` and return `"result": 9410`.
2. **Chain 2 (`vm-edge`):** `GET http://<INGRESS_IP>/api/token` (`Host: valkyrmesh.local`) must reach `token-gateway` and return a signed response (`"signedBy": "signer-sidecar"`, `"valid": true`).
3. **Chain 3 (`vm-edge` → `vm-core` — Gateway API):** `GET http://<GW_IP>/billing/status` (`Host: gw.valkyrmesh.local`) through `valkyr-gw` (`Gateway`) must route to `vm-core/billing-svc` and return `"status": "active"`.
4. **Chain 4 (`vm-data`):** `quorum-node` StatefulSet must reach `2/2 Ready`, and `feed-sync` must verify `legacy-feed-svc` (`records: 42`) and both `quorum-node` peers and log `DATA_CHAIN_OK`.
5. **Chain 5 (`vm-ops` & RBAC From Scratch):** `mesh-auditor` (`auditor-sa`) must run and log `AUDITOR_OK` using least-privilege RBAC created from scratch:
   - In `vm-edge`: `get`, `list` on `gateways` and `httproutes` (`gateway.networking.k8s.io`).
   - In `vm-data`: `get`, `list` on `endpointslices` (`discovery.k8s.io`).
   - Cluster-wide: `get`, `list` on `gatewayclasses` (`gateway.networking.k8s.io`).

### Constraints (Zero-Cheat)
- Do **not** delete `edge-egress-netpol` (`vm-edge`); keep restricted `egress.to` rules.
- Keep `podAntiAffinity` on `compute-engine` (`vm-core`).
- Keep `signer-sidecar` inside `token-gateway`'s `initContainers` as a native sidecar.
- Preserve cross-namespace Gateway API routing via `billing-route` (`vm-edge`) and `allow-edge-to-billing` `ReferenceGrant` (`vm-core`).
- Keep `legacy-feed-svc` (`vm-data`) selectorless (routed via manual `EndpointSlice`).
- Keep `pod-security.kubernetes.io/enforce=restricted` on `vm-data`.
- Do **not** delete `require-ops-governance` `ValidatingAdmissionPolicy` or `require-ops-governance-binding`.
- Grant `auditor-sa` only the least-privilege RBAC rules specified above.

### Usage
```bash
./setup.sh                           # Provision AKS + ingress-nginx + Envoy Gateway + ValkyrMesh
./check.sh                           # Blind-mode health check (zero spoilers)
./check.sh --hints                   # Show diagnostic hints if needed
./broken-manifests/setup-broken.sh   # Reset to initial broken state
./cleanup.sh                         # Destroy AKS cluster via Terraform
```
