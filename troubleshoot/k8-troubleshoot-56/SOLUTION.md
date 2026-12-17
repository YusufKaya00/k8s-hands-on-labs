# Solution — k8-troubleshoot-56 (HeliosGrid v1.0 — AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe — 5 Zincir / 12 Kök Neden (6 Network/Cloud + 6 Genel Obje/Güvenlik)

1. **Chain 1 (`gateway-api` → `quote-engine` — `hg-edge` → `hg-core`):**
   - **1A (`templates/10-gateway-quote.yaml` — Ingress `ingressClassName` — Network):** `gateway-ingress` üzerinde `ingressClassName: nginx-external` tanımlıdır; kurulu IngressClass adı `nginx` olduğundan adres almaz (`404`). `ingressClassName: nginx` yapılmalı.
   - **1B (`templates/10-gateway-quote.yaml` — Service Named `targetPort` — Network/Service):** `quote-svc` `targetPort: http-quote` arar, ancak `quote-engine` podundaki container port adı `api-port`'tur (Endpoints/EndpointSlice boş kalır). `targetPort: api-port` (veya `8080`) yapılmalı.
   - **1C (`templates/10-gateway-quote.yaml` — Egress `NetworkPolicy` DNS 53 — Network):** `gateway-egress-netpol` yalnızca `hg-core:8080` çıkışına izin verir, `kube-system` CoreDNS (`UDP/TCP 53`) çıkışını engeller. `kube-system` için `UDP/TCP 53` egress kuralı eklenmeli (`NetworkPolicy` ve `hg-core` kısıtlaması silinmemeli).

2. **Chain 2 (`upload-api` — `hg-edge`):**
   - **2A (`values.yaml` — Ingress `proxy-body-size` — Network):** `uploadApi.ingress.proxyBodySize: "512k"` nedeniyle 2 MiB POST isteği `413 Request Entity Too Large` döner. `"5m"` yapılmalı.
   - **2B (`templates/20-upload-api.yaml` — `secretKeyRef` Anahtar Uyuşmazlığı — Obje):** `upload-api` env tanımında `secretKeyRef.key: signing-token` ister, ancak `upload-secret` içindeki anahtar `token`'dır (`CreateContainerConfigError`). `key: token` yapılmalı.

3. **Chain 3 (`telemetry-lb` Azure LoadBalancer — `hg-core`):**
   - **3A (`templates/30-telemetry-lb.yaml` — `readinessProbe` Path + `externalTrafficPolicy: Local` — Cloud/Network):** `telemetry-lb` `/readyz` sunar ama `readinessProbe` `/health-check` kontrol ettiği için pod `0/1 NotReady` kalır ve Azure LB `Local` health probe başarısız olur. `path: /readyz` yapılmalı (`externalTrafficPolicy: Local` korunmalı).
   - **3B (`values.yaml` — Service `selector` Uyuşmazlığı — Network):** `telemetryLb.service.selectorApp: telemetry-gateway` tanımlıdır, oysa pod etiketi `app: telemetry-lb`'dir. `selectorApp: telemetry-lb` yapılmalı.

4. **Chain 4 (`snapshot-worker` — `hg-data`):**
   - **4A (`templates/40-snapshot-worker.yaml` — Headless StatefulSet `serviceName` — Network/Obje):** `snapshot-store` StatefulSet `serviceName: snapshot-svc` kullanır, ancak headless Service adı `snapshot-headless`'tır (`NXDOMAIN`). `serviceName: snapshot-headless` yapılıp immutable StatefulSet silinerek yeniden oluşturulmalı (`kubectl delete statefulset snapshot-store -n hg-data`).
   - **4B (`values.yaml` — Azure Disk PVC `accessModes` — Cloud/Obje):** `snapshotWorker.pvc.accessMode: ReadWriteMany` Azure Disk CSI (`managed-csi`) tarafından desteklenmez (`Pending`). `ReadWriteOnce` yapılıp immutable PVC silinerek yeniden oluşturulmalı (`kubectl delete pvc snapshot-pvc -n hg-data`).
   - **4C (`templates/40-snapshot-worker.yaml` — `readOnlyRootFilesystem` + `/tmp` `emptyDir` — Obje/Güvenlik):** `snapshot-worker` `readOnlyRootFilesystem: true` ile `/tmp/snap.lock` yazarken `Read-only file system` hatası alır. `readOnlyRootFilesystem: true` ve `runAsNonRoot: true` korunarak `/tmp` için `emptyDir` volume ve `volumeMount` eklenmeli.

5. **Chain 5 (`policy-inspector` & Sıfırdan RBAC — `hg-ops`):**
   - **5A (`values.yaml` — `ResourceQuota` `requests.memory` — Obje):** `ops-quota` en fazla `requests.memory: 128Mi` izin verirken `policyInspector.resources.requests.memory: 256Mi` nedeniyle pod oluşturulamaz (`FailedCreate`). `requests.memory: 64Mi`, `limits.memory: 128Mi` yapılmalı (`ops-quota` silinmemeli).
   - **5B (Sıfırdan RBAC — Obje/Güvenlik):** `inspector-sa` (`hg-ops`) için `hg-core` içinde `services` (`""`) ve `endpointslices` (`discovery.k8s.io`) okuyan (`get`, `list`) `Role` + `RoleBinding` ve küme genelinde `nodes` (`""`) okuyan (`get`, `list`) `ClusterRole` + `ClusterRoleBinding` oluşturulmalı (`solution/rbac-solution.yaml`).

### Hızlı Referans Uygulama
```bash
cp solution/templates/*.yaml helm/heliosgrid/templates/
kubectl delete statefulset snapshot-store -n hg-data --ignore-not-found
kubectl delete pvc snapshot-pvc -n hg-data --ignore-not-found
helm upgrade --install heliosgrid ./helm/heliosgrid -f ./solution/values-solution.yaml
kubectl apply -f ./solution/rbac-solution.yaml
./check.sh
```

---

## 🇬🇧 English — 5 Chains / 12 Root Causes (6 Network/Cloud + 6 General Objects/Security)

1. **Chain 1 (`gateway-api` → `quote-engine`):**
   - **1A:** Change `gateway-ingress` `ingressClassName` from `nginx-external` to `nginx`.
   - **1B:** Match `quote-svc` named `targetPort` to `api-port` (matching `quote-engine` container port name).
   - **1C:** Add `kube-system` `UDP/TCP 53` egress rule to `gateway-egress-netpol` (keep the NetworkPolicy).
2. **Chain 2 (`upload-api`):**
   - **2A:** Increase `uploadApi.ingress.proxyBodySize` from `"512k"` to `"5m"`.
   - **2B:** Fix `upload-api` `SIGNING_TOKEN` `secretKeyRef.key` from `signing-token` to `token`.
3. **Chain 3 (`telemetry-lb`):**
   - **3A:** Fix `telemetry-lb` `readinessProbe.httpGet.path` from `/health-check` to `/readyz` (keep `externalTrafficPolicy: Local`).
   - **3B:** Fix `telemetryLb.service.selectorApp` from `telemetry-gateway` to `telemetry-lb`.
4. **Chain 4 (`snapshot-worker`):**
   - **4A:** Fix `snapshot-store` StatefulSet `serviceName` from `snapshot-svc` to `snapshot-headless` (recreate immutable StatefulSet).
   - **4B:** Change `snapshotWorker.pvc.accessMode` from `ReadWriteMany` to `ReadWriteOnce` for Azure Disk CSI (recreate immutable PVC).
   - **4C:** Mount an `emptyDir` volume at `/tmp` while keeping `readOnlyRootFilesystem: true` and `runAsNonRoot: true`.
5. **Chain 5 (`policy-inspector` & RBAC From Scratch):**
   - **5A:** Lower `policyInspector.resources.requests.memory` to `64Mi` (`limits.memory: 128Mi`) to fit within `ops-quota` (`requests.memory: 128Mi`).
   - **5B:** Apply least-privilege RBAC (`solution/rbac-solution.yaml`) for `inspector-sa`: `Role`+`RoleBinding` in `hg-core` for `services` and `discovery.k8s.io/endpointslices`, plus `ClusterRole`+`ClusterRoleBinding` for `nodes`.
