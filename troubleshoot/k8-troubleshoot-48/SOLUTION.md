# StratoFlow v1.0 (Lab 48) — Solution & Root Cause Analysis

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Kök Nedenler ve Çözümler (4 Zincir / 8 Kök Neden)

1. **Zincir 1 (`checkout-api`, `GET /checkout/items`)**
   - **Hata 1A (Node Taint / Toleration eksikliği — `values.yaml`):** Worker node üzerinde `dedicated=strato-edge:NoSchedule` taint'i bulunur ancak `checkoutApi.tolerations: []` boştur (`Pending`). Taint silinmeden `values.yaml` içine eşleşen toleration eklenmelidir.
   - **Hata 1B (Ingress `pathType: Exact` — `templates/edge.yaml`):** `checkout-ingress` üzerinde `path: /checkout` için `pathType: Exact` sabitlidir; `/checkout/items` isteği `404` döner. `templates/edge.yaml` içinde `pathType: Prefix` yapılmalıdır.

2. **Zincir 2 (`billing-api`, `GET /billing/summary`)**
   - **Hata 2A (Yanlış `configMapKeyRef` adı — `templates/edge.yaml`):** `billing-api` ortam değişkeni `billing-cfg` ConfigMap'ini arar; oysa ConfigMap adı `billing-config`'dir (`CreateContainerConfigError`). `templates/edge.yaml` içinde `name: billing-config` yapılmalıdır.
   - **Hata 2B (`livenessProbe` yanlış port — `values.yaml`):** `billingApi.probes.liveness.port: 9090` tanımlıdır; uygulama `8080` portunda dinlediği için sürekli yeniden başlar. `values.yaml` içinde `port: 8080` yapılmalıdır.

3. **Zincir 3 (`stream-api` → `cache-store`, `GET /stream/latest`)**
   - **Hata 3A (StatefulSet `serviceName` uyuşmazlığı — `templates/core.yaml`):** `cache-store` StatefulSet'i `serviceName: cache-headless` tanımlar; oysa headless Service adı `cache-store-headless`'tır (`NXDOMAIN` / `502`). `templates/core.yaml` içinde `serviceName: cache-store-headless` yapılıp StatefulSet yeniden oluşturulmalıdır (`kubectl delete sts cache-store -n strato-core`).
   - **Hata 3B (`NetworkPolicy` yanlış `podSelector` etiketi — `templates/core.yaml`):** `cache-store-netpol` yalnızca `role: stream-reader` etiketli pod'lara izin verir; `stream-api` ise `app: stream-api` etiketlidir (`502`). `cache-store-netpol` silinmeden `app: stream-api` olarak güncellenmelidir.

4. **Zincir 4 (`metrics-collector` — `strato-ops`)**
   - **Hata 4A (Olmayan `storageClassName` — `values.yaml`):** `metrics-pvc` için `storageClassName: fast-ssd` tanımlıdır; Kind kümesinde mevcut StorageClass `standard`'dır (`Pending`). `values.yaml` içinde `storageClassName: standard` yapılıp PVC yeniden oluşturulmalıdır (`kubectl delete pvc metrics-pvc -n strato-ops`).
   - **Hata 4B (`RoleBinding` yanlış subject namespace — `templates/ops.yaml`):** `metrics-collector-rb`, `metrics-collector-sa` hesabını `strato-edge` namespace'inde arar; oysa pod `strato-ops` içindedir (`ERR:403`). `templates/ops.yaml` içinde `subjects[0].namespace: {{ .Values.namespaces.ops }}` yapılmalıdır.

### Çözümü Uygulama
`templates/edge.yaml`, `templates/core.yaml` ve `templates/ops.yaml` düzeltmelerini yaptıktan sonra:
```bash
kubectl delete statefulset cache-store -n strato-core --ignore-not-found
kubectl delete pvc metrics-pvc -n strato-ops --ignore-not-found
helm upgrade --install stratoflow ./helm/stratoflow -f ./solution/values-solution.yaml
./check.sh
```

---

## 🇬🇧 English

### Root Causes & Fixes (4 Chains / 8 Root Causes)

1. **Chain 1 (`checkout-api`, `GET /checkout/items`)**
   - **Defect 1A (Missing Toleration for Worker Taint — `values.yaml`):** The worker node is tainted `dedicated=strato-edge:NoSchedule`, but `checkoutApi.tolerations` is empty (`Pending`). Keep the taint intact and add the matching toleration in `values.yaml`.
   - **Defect 1B (Ingress `pathType: Exact` — `templates/edge.yaml`):** `checkout-ingress` hardcodes `pathType: Exact` on `/checkout`, causing `/checkout/items` to return `404`. Change `pathType` to `Prefix` in `templates/edge.yaml`.

2. **Chain 2 (`billing-api`, `GET /billing/summary`)**
   - **Defect 2A (Wrong `configMapKeyRef` Name — `templates/edge.yaml`):** `billing-api` references `billing-cfg`, while the ConfigMap is named `billing-config` (`CreateContainerConfigError`). Fix `name: billing-config` in `templates/edge.yaml`.
   - **Defect 2B (Wrong `livenessProbe` Port — `values.yaml`):** `billingApi.probes.liveness.port` is `9090` while the server listens on `8080`. Change it to `8080` in `values.yaml`.

3. **Chain 3 (`stream-api` → `cache-store`, `GET /stream/latest`)**
   - **Defect 3A (StatefulSet `serviceName` Mismatch — `templates/core.yaml`):** `cache-store` sets `serviceName: cache-headless` instead of `cache-store-headless`, breaking pod DNS resolution (`502`). Update `serviceName` to `cache-store-headless` and recreate the StatefulSet.
   - **Defect 3B (`NetworkPolicy` `podSelector` Mismatch — `templates/core.yaml`):** `cache-store-netpol` allows `role: stream-reader` instead of `app: stream-api`. Keep the NetworkPolicy and update the selector to `app: stream-api`.

4. **Chain 4 (`metrics-collector` — `strato-ops`)**
   - **Defect 4A (Non-existent `storageClassName` — `values.yaml`):** `metrics-pvc` requests `fast-ssd` instead of Kind's `standard` StorageClass (`Pending`). Change `storageClassName: standard` and recreate the PVC.
   - **Defect 4B (`RoleBinding` Subject Namespace Mismatch — `templates/ops.yaml`):** `metrics-collector-rb` binds `metrics-collector-sa` in `strato-edge` instead of `strato-ops` (`ERR:403`). Update `subjects[0].namespace` to `{{ .Values.namespaces.ops }}`.
