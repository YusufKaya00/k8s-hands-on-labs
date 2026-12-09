# 📚 DevOps Maceram — Seçili Dersler & Konu Bazlı Lablar

> **[🇹🇷 Türkçe](#-türkçe-bölüm) | [🇬🇧 English](#-english-section)**

---

<a id="-türkçe-bölüm"></a>
## 🇹🇷 Türkçe Bölüm

Bu dizin, temel Kubernetes/IaC/Observability projelerim ([`../projects/`](../projects/)) ve günlük genel tekrar / arıza müdahale simülasyonlarım ([`../troubleshoot/`](../troubleshoot/)) dışında, mevcut bilgi haritamda eksik kalan veya kurumsal düzeyde derinleşmek istediğim konulara özel **teori + konu bazlı uygulamalı lab** alanıdır.

> **Ana Kaynak & Referans:**  
> Bu bölümdeki ders müfredatı ve teorik okuma/video seçkisi Michael Cade'in açık kaynak [**90DaysOfDevOps**](https://github.com/MichaelCade/90DaysOfDevOps) reposundan (`2022`, `2023`, `2024` edisyonları — CC BY-NC-SA 4.0) mevcut seviyeme uygun başlıklar seçilerek oluşturulmuştur.  
> - **2022 Ana Yol Haritası:** [2022.md](https://github.com/MichaelCade/90DaysOfDevOps/blob/main/2022.md)  
> - **2023 DevSecOps Edisyonu:** [2023.md](https://github.com/MichaelCade/90DaysOfDevOps/blob/main/2023.md)  
> - **2024 Community Edisyonu:** [2024.md](https://github.com/MichaelCade/90DaysOfDevOps/blob/main/2024.md) | [🎬 2024 YouTube Playlist (91 Oturum)](https://www.youtube.com/playlist?list=PLsKoqAvws1psCnkDaTPRHaqcTLSTPDFBR)

### 📂 Klasör Düzeni & Çalışma Mantığı

Her ders klasörünün içinde:
1. **`README.md`:** İlgili `90DaysOfDevOps` **birebir gün linkleri**, **doğrudan YouTube video linkleri** ve hap Türkçe/İngilizce teori özeti bulunur.
2. **`lab-1/`, `lab-2/`, ... (Konuya Özel Lablar):** O dersle ilgili kurduğumuz kurulum veya break-and-fix labları doğrudan ders klasörünün altında tutulur. Böylece geriye dönüp baktığımda hangi konudan kaç lab yaptığımı tek yerden görebilirim.

*(Not: Günlük genel tekrar K8s/Terraform simülasyonları ayrı olarak [`../troubleshoot/`](../troubleshoot/) dizininde devam etmektedir.)*

### 🧭 Seçilen Ders Haritası & İlerleme Durumu

| # | Ders Klasörü | Odak Konu | `90DaysOfDevOps` Kaynağı | Durum | Yapılan Lab Sayısı |
| :-: | :--- | :--- | :--- | :---: | :---: |
| **01** | [**01-logging-pipeline**](./01-logging-pipeline/README.md) | Merkezi Loglama & Log Pipeline (ELK / Fluentd / FluentBit / EFK + OpenTelemetry) | `2022` Days 79–82 + `2024` Day 12, 29 | 🟡 Aktif | 1 ([Lab 1](./01-logging-pipeline/lab-1/README.md)) |
| **02** | [**02-backup-disaster-recovery**](./02-backup-disaster-recovery/README.md) | Veri Koruma, Stateful Backup & Disaster Recovery (Velero, Kanister, K10) | `2022` Days 84–90 + `2023` Days 65–66, 68–69 + `2024` Day 11 | 🟡 Aktif | 1 ([Lab 1](./02-backup-disaster-recovery/lab-1/README.md)) |
| **03** | [**03-secrets-management-vault**](./03-secrets-management-vault/README.md) | Secrets Management, HashiCorp Vault, Dynamic Creds & TLS | `2023` Days 35–41 + `2024` Day 39 | 🟡 Aktif | 1 ([Lab 1](./03-secrets-management-vault/lab-1/README.md)) |
| **04** | [**04-devsecops-runtime-security**](./04-devsecops-runtime-security/README.md) | İleri DevSecOps: SAST/DAST, Auditing, Falco, Tetragon & Runtime Defense | `2023` Days 02–20, 24, 28–34 + `2024` Day 09, 14, 69, 84 | 🟡 Aktif | 1 ([Lab 1](./04-devsecops-runtime-security/lab-1/README.md)) |
| **05** | [**05-day2-ops-rbac-platform**](./05-day2-ops-rbac-platform/README.md) | Day-2 Ops, Service Mesh, Multi-Cluster Add-Ons & Ansible K8s RBAC | `2023` Days 77–83, 86–89 + `2024` Day 04, 06, 17, 18, 27, 36, 43, 63, 68, 90 | 🟡 Aktif | 1 ([Lab 1](./05-day2-ops-rbac-platform/lab-1/README.md)) |

---

<a id="-english-section"></a>
## 🇬🇧 English Section

Beyond core Kubernetes/IaC/Observability platform projects ([`../projects/`](../projects/)) and daily incident triage drills ([`../troubleshoot/`](../troubleshoot/)), this directory organizes **curated theoretical lessons and topic-specific hands-on labs** targeting specialized DevOps/SRE blind spots.

> **Source & Attribution:**  
> Topics, day links, and curated video sessions are selected from Michael Cade's open-source [**90DaysOfDevOps**](https://github.com/MichaelCade/90DaysOfDevOps) repository (`2022`, `2023`, and `2024` editions — CC BY-NC-SA 4.0):  
> - **2022 Foundational Track:** [2022.md](https://github.com/MichaelCade/90DaysOfDevOps/blob/main/2022.md)  
> - **2023 DevSecOps Track:** [2023.md](https://github.com/MichaelCade/90DaysOfDevOps/blob/main/2023.md)  
> - **2024 Community Edition:** [2024.md](https://github.com/MichaelCade/90DaysOfDevOps/blob/main/2024.md) | [🎬 2024 YouTube Playlist (91 Sessions)](https://www.youtube.com/playlist?list=PLsKoqAvws1psCnkDaTPRHaqcTLSTPDFBR)

### 📂 Directory Convention

Each lesson folder contains:
1. **`README.md`:** Direct links to matching `90DaysOfDevOps` days, verified YouTube video sessions, and concise key takeaways.
2. **`lab-1/`, `lab-2/`, ...:** Topic-specific hands-on and break-and-fix labs stored directly inside the owning lesson folder for clean progress tracking.

### 🧭 Selected Lessons Index

| # | Lesson Folder | Focus Area | `90DaysOfDevOps` Source | Status | Labs Built |
| :-: | :--- | :--- | :--- | :---: | :---: |
| **01** | [**01-logging-pipeline**](./01-logging-pipeline/README.md) | Centralized Logging & Tracing (ELK / Fluentd / FluentBit / EFK + OpenTelemetry) | `2022` Days 79–82 + `2024` Day 12, 29 | 🟡 Active | 1 ([Lab 1](./01-logging-pipeline/lab-1/README.md)) |
| **02** | [**02-backup-disaster-recovery**](./02-backup-disaster-recovery/README.md) | Data Protection, Stateful Backup & Disaster Recovery (Velero, Kanister, K10) | `2022` Days 84–90 + `2023` Days 65–66, 68–69 + `2024` Day 11 | 🟡 Active | 1 ([Lab 1](./02-backup-disaster-recovery/lab-1/README.md)) |
| **03** | [**03-secrets-management-vault**](./03-secrets-management-vault/README.md) | Secrets Management, HashiCorp Vault, Dynamic Credentials & TLS | `2023` Days 35–41 + `2024` Day 39 | 🟡 Active | 1 ([Lab 1](./03-secrets-management-vault/lab-1/README.md)) |
| **04** | [**04-devsecops-runtime-security**](./04-devsecops-runtime-security/README.md) | Advanced DevSecOps: SAST/DAST, Auditing, Falco, Tetragon & Runtime Defense | `2023` Days 02–20, 24, 28–34 + `2024` Day 09, 14, 69, 84 | 🟡 Active | 1 ([Lab 1](./04-devsecops-runtime-security/lab-1/README.md)) |
| **05** | [**05-day2-ops-rbac-platform**](./05-day2-ops-rbac-platform/README.md) | Day-2 Ops, Service Mesh, Multi-Cluster Add-Ons & Ansible K8s RBAC | `2023` Days 77–83, 86–89 + `2024` Day 04, 06, 17, 18, 27, 36, 43, 63, 68, 90 | 🟡 Active | 1 ([Lab 1](./05-day2-ops-rbac-platform/lab-1/README.md)) |
