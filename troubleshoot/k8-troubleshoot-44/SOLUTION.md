# StratoPulse v1.0 (Lab 44) — Root Cause Analysis & Solution

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

Bu lab **5 çok katmanlı zincir (10 kök neden)** içerir. Her zincirde **A katmanı** çözüldüğünde **B katmanı** ortaya çıkar.

### Zincir 1: `checkout-web` → `fraud-engine` (`/checkout/pay`)
- **Katman 1A — Ingress `proxy-read-timeout: "1"`:** `checkout-web` yanıt üretmek için `2.5s` beklerken `Ingress/checkout-ingress` üzerindeki `nginx.ingress.kubernetes.io/proxy-read-timeout: "1"` annotation'ı `504 Gateway Time-out` üretir. Annotation'ı `"10"` yapın veya kaldırın.
- **Katman 1B — `Service/fraud-engine` `targetPort: 9090`:** 1A düzelince istek `checkout-web`'e geçer, ancak `Service/fraud-engine` (`pulse-core`) `targetPort: 9090` ile yanlış porta gider (`fraud-engine` `:8080` dinler). `targetPort: 8080` yapın.

### Zincir 2: `session-store` → `session-api` (`/session/check`)
- **Katman 2A — `readOnlyRootFilesystem: true` + `/tmp` eksik:** `Deployment/session-store` içindeki `seed-session` initContainer'ı `/tmp/seed.lock` yazar ama `/tmp` için `emptyDir` mount yoktur (`Init:CrashLoopBackOff`). `readOnlyRootFilesystem: true` ayarını silmeden container'a `/tmp` `emptyDir` volumeMount ekleyin.
- **Katman 2B — `Secret/session-secret` key uyuşmazlığı:** Podlar açılınca `/session/check` `401` döner; `pulse-edge/Secret/session-secret` `api-key: "pulse-staging-key"` yerine `session-store`'un beklediği `"pulse-prod-key-44"` ile güncellenmelidir.

### Zincir 3: `audit-archiver` (`pulse-jobs`)
- **Katman 3A — `LimitRange/jobs-limits` aşımı:** `pulse-jobs` içindeki `LimitRange` `max.memory: 128Mi` zorunlu kılar, fakat `audit-archiver` `256Mi` ister (`FailedCreate`). `audit-archiver` memory request/limit değerlerini `48Mi`/`96Mi` (`<= 128Mi`) yapın (`jobs-limits`'i silmeyin!).
- **Katman 3B — `Role/audit-writer-role` `apiGroups` hatası:** Pod çalıştığında `configmaps` için `apiGroups: ["apps"]` yazıldığından `403 Forbidden` alır. `apiGroups: [""]` yapın.

### Zincir 4: `search-api` (`/search/query/items`)
- **Katman 4A — `livenessProbe` erken kill (`CrashLoopBackOff`):** `search-api` açılışta `15s` index ısıtması yapar, fakat `livenessProbe` (`initialDelaySeconds: 1`, `periodSeconds: 2`, `failureThreshold: 2`) ~5s içinde podu öldürür. `initialDelaySeconds: 18` (veya `startupProbe`) ekleyin.
- **Katman 4B — Ingress `pathType: Exact`:** `/search/query/items` isteği `Ingress/search-ingress` (`path: /search/query`, `pathType: Exact`) yüzünden `404` alır. `pathType: Prefix` yapın.

### Zincir 5: `telemetry-agent` DaemonSet (`pulse-jobs` → `pulse-core`)
- **Katman 5A — `NoExecute` Taint vs `NoSchedule` Toleration:** Node üzerinde `pulse-tier=edge:NoExecute` taint'i varken `DaemonSet/telemetry-agent` yalnızca `effect: NoSchedule` tolere eder (`1/2` pod). Toleration `effect: NoExecute` yapın (node taint'ini silmeyin!).
- **Katman 5B — Cross-NS `NetworkPolicy/pulse-core-ingress` etiket eksiği:** `pulse-core-ingress` sadece `pulse-jobs` içindeki `tier: agent` etiketli podlara izin verir; `DaemonSet/telemetry-agent` pod şablonuna `tier: agent` label'ı ekleyin (`NetworkPolicy`'i silmeyin!).

---

## 🇬🇧 English

1. **Chain 1 (`/checkout/pay`):** Raise/remove `proxy-read-timeout: "1"` on `Ingress/checkout-ingress` (1A), then fix `Service/fraud-engine` `targetPort: 9090 -> 8080` (1B).
2. **Chain 2 (`/session/check`):** Mount an `emptyDir` at `/tmp` on `seed-session` while preserving `readOnlyRootFilesystem: true` (2A), then update `Secret/session-secret` `api-key` to `"pulse-prod-key-44"` (2B).
3. **Chain 3 (`audit-archiver`):** Lower `audit-archiver` memory requests/limits within `LimitRange/jobs-limits` (`<= 128Mi`) (3A), then fix `Role/audit-writer-role` `apiGroups: ["apps"] -> [""]` for `configmaps` (3B).
4. **Chain 4 (`/search/query/items`):** Increase `search-api` `livenessProbe.initialDelaySeconds` above the 15s warmup (4A), then change `Ingress/search-ingress` `pathType: Exact -> Prefix` (4B).
5. **Chain 5 (`telemetry-agent`):** Change DaemonSet toleration `effect: NoSchedule -> NoExecute` (5A), then add label `tier: agent` to `DaemonSet/telemetry-agent` pod template to satisfy `NetworkPolicy/pulse-core-ingress` (5B).
