# Фінальний проєкт: інфраструктура DevOps на AWS

Повна інфраструктура DevOps в AWS (регіон `us-west-2`), описана в Terraform:
мережа, кластер Kubernetes, реєстр образів, база даних, CI/CD і моніторинг.

| Компонент | Реалізація |
|---|---|
| Мережа | VPC `10.0.0.0/16`: 3 публічні та 3 приватні підмережі в 3 AZ, Internet Gateway, NAT Gateway |
| Kubernetes | Amazon EKS, 2 вузли `c7i-flex.large` у приватних підмережах, EBS CSI driver, OIDC (IRSA) |
| Реєстр образів | Amazon ECR `final-project-django` зі скануванням при push |
| База даних | Amazon RDS PostgreSQL 17 (універсальний модуль: RDS або Aurora через `use_aurora`) |
| CI | Jenkins (Helm + JCasC), агенти Kubernetes із Kaniko |
| CD | Argo CD (Helm), GitOps-репозиторій із Helm-чартом застосунку |
| Моніторинг | Prometheus + Grafana (kube-prometheus-stack), Metrics Server |
| Автомасштабування | HPA застосунку (2–6 подів за CPU), група вузлів EKS 2–3 вузли |

## Архітектура

```mermaid
flowchart TB
    dev([Розробник]) -->|git push| repo[(GitHub goit-devops<br/>гілка final-project)]
    subgraph AWS["AWS us-west-2"]
        ECR[(ECR)]
        SM[(Secrets Manager)]
        subgraph VPC["VPC 10.0.0.0/16"]
            subgraph pub["Публічні підмережі"]
                NAT[NAT Gateway]
                LB[Load Balancer застосунку]
            end
            subgraph priv["Приватні підмережі"]
                subgraph EKS["EKS"]
                    J[Jenkins] --> K[Агент Kaniko]
                    A[Argo CD]
                    APP[django-app<br/>Deployment + HPA]
                    MON[Prometheus + Grafana]
                end
                RDS[(RDS PostgreSQL)]
            end
        end
    end
    repo -->|Jenkinsfile, код| K
    K -->|push vN| ECR
    K -->|commit image.tag = vN| gitops[(GitHub goit-devops-gitops)]
    gitops --> A
    A -->|sync| APP
    ECR -->|pull| APP
    APP -->|5432| RDS
    SM -.->|пароль → Secret django-db| APP
    MON -.->|метрики| APP
    LB --> APP
```

## Структура проєкту

```
final-project/
├── main.tf                  # провайдери, модулі, Secret із параметрами RDS для застосунку
├── backend.tf               # стейт у S3, блокування в DynamoDB
├── variables.tf             # змінні (GitHub, репозиторії, параметри БД)
├── outputs.tf               # виводи: команди port-forward, паролі, endpoint БД тощо
├── terraform.tfvars.example # шаблон змінних (terraform.tfvars — у .gitignore)
├── modules/
│   ├── s3-backend/          # S3 + DynamoDB для стейтів
│   ├── vpc/                 # VPC, підмережі, IGW, NAT, маршрути
│   ├── ecr/                 # репозиторій образів
│   ├── eks/                 # кластер, вузли, OIDC; aws_ebs_csi_driver.tf — EBS CSI driver
│   ├── rds/                 # RDS instance або Aurora Cluster (use_aurora)
│   ├── jenkins/             # Helm-установка Jenkins + JCasC
│   ├── argo_cd/             # Helm-установка Argo CD + чарт Applications (charts/)
│   └── monitoring/          # Helm-установка kube-prometheus-stack (Prometheus, Grafana)
├── charts/
│   └── django-app/          # Helm-чарт застосунку: Deployment, Service, ConfigMap, HPA
└── Django/
    ├── app/                 # код Django (config, core, manage.py, requirements.txt)
    ├── Dockerfile           # образ застосунку
    ├── Jenkinsfile          # CI-pipeline
    ├── docker-compose.yaml  # локальний запуск: Django + PostgreSQL + Nginx
    └── nginx/               # конфігурація Nginx для docker-compose
```

У структурі із завдання файл модуля Argo CD названо `jenkins.tf` (схоже на описку) — тут він `argo_cd.tf`.
Модуль `monitoring` додано, бо Prometheus і Grafana входять до обов'язкових компонентів.

## Безпека

**Мережа (VPC).**

- Вузли EKS і база RDS — лише в **приватних підмережах**, без публічних IP; вихід в інтернет — через NAT.
- Назовні відкрито тільки балансувальник застосунку. Jenkins, Argo CD, Grafana і Prometheus мають
  сервіси типу `ClusterIP` і доступні **лише через `kubectl port-forward`** з правами до кластера.

**IAM.**

- Окремі ролі з мінімальними політиками AWS: control plane EKS, вузли (EKS, CNI, читання ECR), EBS CSI driver.
- **IRSA**: агенти Jenkins отримують право push в ECR через роль ServiceAccount — ключі AWS у Jenkins не зберігаються.
- Доступ до кластера — через EKS Access Entries (адміністратор — творець кластера).

**Security Groups.**

- RDS: вхід лише на порт 5432 і лише з CIDR VPC (`10.0.0.0/16`).
- Групи EKS керуються AWS: вузли приймають трафік від control plane і один від одного.

**Секрети та шифрування.**

- Пароль RDS генерує AWS і зберігає в **Secrets Manager**; Terraform передає його застосунку через Kubernetes Secret.
  У тому ж Secret `django-db` — `DJANGO_SECRET_KEY`, який генерує Terraform (`random_password`).
- Security Group бази: вхід лише з CIDR VPC на порт 5432, вихідних правил немає.
- Образи в CI закріплені за версіями (`kaniko:v1.23.2-debug`, `alpine/git:2.47.2`), образ застосунку
  пушиться лише з унікальним тегом `vN` — без `latest`, тож кожне розгортання відтворюване.
- Токен GitHub — `terraform.tfvars` (поза Git) → Kubernetes Secret → JCasC.
- Шифрування: стейт у S3 (AES-256), диски EBS і RDS, образи в ECR.
- Стейт Terraform — у приватному S3-бакеті з версіюванням і блокуванням у DynamoDB.

## CI/CD

1. Розробник пушить код у `goit-devops` (гілка `final-project`).
2. Jenkins-job **django-ci** (створюється JCasC) запускає pod-агент:
   **Kaniko** збирає `Django/Dockerfile` і пушить образ `final-project-django:vN` в ECR.
3. Контейнер `git` оновлює `image.repository` і `image.tag` у `charts/django-app/values.yaml`
   GitOps-репозиторію `goit-devops-gitops` і пушить коміт у `main`.
4. **Argo CD** помічає коміт і автоматично синхронізує застосунок у namespace `django`.

## Моніторинг і автомасштабування

- **kube-prometheus-stack** у namespace `monitoring`: Prometheus, Grafana, kube-state-metrics, node-exporter.
  Grafana одразу містить дашборди Kubernetes (кластер, namespace, поди, вузли, workload).
- **Metrics Server** (Argo CD Application) дає метрики CPU/пам'яті для HPA і `kubectl top`.
- **HPA** застосунку: від 2 до 6 подів при навантаженні CPU понад 70 %.
- **Група вузлів EKS**: від 2 до 3 вузлів.

## Підготовка

1. Terraform ≥ 1.5, AWS CLI v2, `kubectl`, `helm`; `aws configure` (регіон `us-west-2`),
   IAM-користувач з `AdministratorAccess`.
2. **GitOps-репозиторій** `goit-devops-gitops` (див. розділ нижче): у гілці `main` має лежати
   актуальний чарт `charts/django-app` із цього проєкту.
3. **GitHub-токен** (fine-grained): доступ лише до `goit-devops-gitops`, Contents: Read and write.
4. Змінні:
   ```bash
   cp terraform.tfvars.example terraform.tfvars    # вписати github_token
   ```

## GitOps-репозиторій: як наповнити з нуля

Argo CD розгортає застосунок не з цього репозиторію, а з окремого `goit-devops-gitops`.
Його вміст — копія чарта `charts/django-app`; Jenkins змінює в ньому лише `image.repository` і `image.tag`.

```bash
# 1. Створити на GitHub порожній репозиторій goit-devops-gitops (гілка main)
git clone https://github.com/<user>/goit-devops-gitops.git
cd goit-devops-gitops

# 2. Скопіювати чарт із цього проєкту
mkdir -p charts
cp -r ../goit-devops/final-project/charts/django-app charts/

# 3. Закомітити
git add charts
git commit -m "Add django-app chart"
git push origin main
```

Шлях `charts/django-app` і гілка `main` задані в Argo CD Application (модуль `argo_cd`);
адреса репозиторію — змінна `gitops_repo_url`. Після зміни чарта в цьому проєкті
його треба так само скопіювати в gitops-репозиторій.

## Розгортання

```bash
cd final-project
mv backend.tf backend.tf.disabled        # бакет для стейту ще не існує — перший запуск із локальним стейтом
terraform init
terraform validate

# 1-й прохід: мережа, ECR, EKS (з EBS CSI driver), RDS — 20–25 хв
terraform apply -target=module.s3_backend -target=module.vpc -target=module.ecr -target=module.eks -target=module.rds

# 2-й прохід: Jenkins, Argo CD, моніторинг, Secret для застосунку — 10 хв
terraform apply

# стейт → S3
mv backend.tf.disabled backend.tf
terraform init -migrate-state
```

Два проходи потрібні, бо провайдери Kubernetes і Helm підключаються до кластера,
якого до першого проходу ще не існує.

## Перевірка ресурсів

```bash
aws eks update-kubeconfig --region us-west-2 --name final-project-eks
kubectl get nodes

kubectl get all -n jenkins
kubectl get all -n argocd
kubectl get all -n monitoring
kubectl get all -n django
```

## Доступ до сервісів (port-forward)

| Сервіс | Команда | Адреса | Логін / пароль |
|---|---|---|---|
| Jenkins | `kubectl port-forward svc/jenkins 8080:8080 -n jenkins` | http://localhost:8080 | `admin` / `terraform output -raw jenkins_admin_password` |
| Argo CD | `kubectl port-forward svc/argocd-server 8081:443 -n argocd` | http://localhost:8081 | `admin` / `terraform output -raw argocd_admin_password_command` → виконати |
| Grafana | `kubectl port-forward svc/grafana 3000:80 -n monitoring` | http://localhost:3000 | `admin` / `terraform output -raw grafana_admin_password` |
| Prometheus | `kubectl port-forward svc/prometheus-stack-prometheus 9090:9090 -n monitoring` | http://localhost:9090 | — |

Argo CD працює в режимі `server.insecure` (TLS не налаштовано), тому сторінка відкривається по HTTP.

Якщо `kubectl` запущено на віддаленій машині (наприклад, у віртуальній машині), port-forward
можна прокинути на свій комп'ютер SSH-тунелем:
`ssh -L 8080:localhost:8080 -L 8081:localhost:8081 -L 3000:localhost:3000 user@host`.

## Демонстрація CI/CD

1. Jenkins → job **django-ci** → **Build Now**. У Console Output: збирання Kaniko,
   `Pushed …/final-project-django:vN`, коміт і push у `goit-devops-gitops`, `Finished: SUCCESS`.
2. Образ в ECR:
   ```bash
   aws ecr describe-images --repository-name final-project-django --region us-west-2 \
     --query "imageDetails[].imageTags" --output text
   ```
3. Argo CD → **django-app**: Synced / Healthy на коміті Jenkins; History and Rollback — синхронізація
   з «Initiated by: automated sync policy».
4. Застосунок і підключення до RDS:
   ```bash
   kubectl -n django get svc django-app        # EXTERNAL-IP — адреса застосунку
   ```
   Сторінка показує хост бази `final-project-db.….rds.amazonaws.com` і версію PostgreSQL.

## Перевірка моніторингу та автомасштабування

1. Grafana → Dashboards → **Kubernetes / Compute Resources / Namespace (Pods)**, namespace `django`:
   CPU і пам'ять подів застосунку. Також **Kubernetes / Compute Resources / Cluster** і **Node Exporter / Nodes**.
2. Навантаження на застосунок:
   ```bash
   kubectl -n django run load-generator --rm -it --image=busybox:1.36 --restart=Never -- \
     /bin/sh -c "while true; do wget -q -O- http://django-app > /dev/null; done"
   ```
3. В іншому терміналі `kubectl -n django get hpa django-app -w` — кількість подів зростає (максимум 6; у нашому тесті при 82 % CPU — з 2 до 3);
   у Grafana видно ріст CPU і нові поди.

## Видалення

Застосунок і його балансувальник створює Argo CD, а не Terraform, тому порядок важливий:

```bash
# 1. Applications — Argo CD видалить застосунок і його Load Balancer
kubectl -n argocd delete application django-app metrics-server

# 2. Helm-релізи і Kubernetes-ресурси
terraform destroy -target=module.argo_cd -target=module.jenkins -target=module.monitoring \
  -target=kubernetes_secret_v1.django_db -target=kubernetes_namespace_v1.django

# 3. Решта інфраструктури (стейт спочатку повертаємо локально — бакет теж буде видалено)
mv backend.tf backend.tf.disabled
terraform init -migrate-state
terraform destroy
mv backend.tf.disabled backend.tf
```

> Модуль `monitoring` містить `terraform_data.cleanup_prometheus_crs`: під час destroy він
> спершу видаляє об'єкти `Prometheus`/`Alertmanager`, поки оператор ще працює. Без цього
> видалення `kube-prometheus-stack` зависає (finalizer на об'єкті Prometheus). Якщо все ж
> зависло — зніміть finalizer вручну:
> `kubectl patch prometheus prometheus-stack-prometheus -n monitoring --type=merge -p '{"metadata":{"finalizers":null}}'`

## Результати

Проєкт розгорнуто в AWS (us-west-2) 21.12.2026, перевірено і видалено того ж дня.

### 1. Інфраструктура (Terraform)

Фаза 1 — VPC, EKS, ECR, RDS, S3-бекенд: `Apply complete! Resources: 47 added`. RDS створено
як звичайний інстанс PostgreSQL 17.12 (`db_type = "RDS instance"`).

![terraform apply, фаза 1](screenshots/01-terraform-apply-phase1.jpg)

Вузли EKS у статусі Ready:

![kubectl get nodes](screenshots/02-eks-nodes.jpg)

Фаза 2 — Jenkins, Argo CD, Prometheus + Grafana, Secret для БД: `13 added`.
Паролі в outputs позначені як `<sensitive>`.

![terraform apply, фаза 2](screenshots/03-terraform-apply-phase2.jpg)

Стейт перенесено в S3 (`terraform init -migrate-state`):

![migrate state](screenshots/04-state-migrate-s3.jpg)

### 2. Сервіси в кластері

`kubectl get all -n jenkins` і `-n argocd` — усі поди Running, сервіси типу ClusterIP
(доступ лише через port-forward):

![get all jenkins, argocd](screenshots/05-get-all-jenkins-argocd.jpg)

`kubectl get all -n monitoring` і Secret `django-db` з 5 ключами (хост, порт, БД, користувач, пароль з Secrets Manager):

![get all monitoring](screenshots/06-get-all-monitoring-secret.jpg)

До першої збірки образу в ECR ще немає, тому поди `django-app` у статусі `InvalidImageName`, а
застосунок в Argo CD — Degraded. Це очікувано:

![поди до першої збірки](screenshots/07-pods-before-first-build.jpg)
![Argo CD до збірки](screenshots/09-argocd-before-build.jpg)

Jenkins (`kubectl port-forward svc/jenkins 8080:8080 -n jenkins`) — job `django-ci` створено через JCasC:

![Jenkins](screenshots/08-jenkins-job.jpg)

### 3. CI/CD

Збірка #1: Jenkins запускає агент-под (kaniko + git), Kaniko збирає образ і пушить у ECR
`final-project-django:v1` і `latest`, потім Jenkins оновлює тег у gitops-репозиторії (коміт `fee5121`):

![старт збірки](screenshots/13-jenkins-build-start.jpg)
![kaniko push](screenshots/14-jenkins-kaniko-push.jpg)
![build SUCCESS](screenshots/15-jenkins-build-success.jpg)
![ECR](screenshots/16-ecr-image.jpg)

Argo CD (`kubectl port-forward svc/argocd-server 8081:443 -n argocd`) автоматично синхронізував
`django-app` до коміту `fee5121`: Synced / Healthy, у дереві — Deployment, Service, ConfigMap, HPA:

![Argo CD Synced Healthy](screenshots/17-argocd-synced-healthy.jpg)
![Argo CD дерево](screenshots/18-argocd-app-tree.jpg)

Застосунок доступний через LoadBalancer і підключений до RDS:

![pods і svc](screenshots/19-django-pods-svc.jpg)
![застосунок](screenshots/20-app-rds.jpg)

### 4. Моніторинг

Grafana (`kubectl port-forward svc/grafana 3000:80 -n monitoring`) — дашборди kube-prometheus-stack,
дашборд кластера по namespace:

![Grafana dashboards](screenshots/10-grafana-dashboards.jpg)
![Grafana cluster](screenshots/11-grafana-cluster.jpg)

Prometheus — усі цілі в стані UP:

![Prometheus targets](screenshots/12-prometheus-targets.jpg)

### 5. Автомасштабування (HPA)

Під навантаженням CPU зріс до 82 % (ціль 70 %) — HPA збільшив кількість подів з 2 до 3,
після чого навантаження розподілилося (~55 %) і масштабування зупинилося:

![HPA scale up](screenshots/21-hpa-scale-up.jpg)
![Grafana під навантаженням](screenshots/22-grafana-load.jpg)

Після зняття навантаження CPU впав до 5 %, і HPA повернув 2 поди (мінімум):

![HPA scale down](screenshots/23-hpa-scale-down.jpg)
![Grafana після навантаження](screenshots/24-grafana-after-load.jpg)

### 6. Видалення

Усі ресурси видалено командами з розділу «Видалення» (`13 destroyed`, потім `47 destroyed`).

## Вартість

EKS (~0,10 $/год) + 2 × c7i-flex.large (~0,17 $/год) + NAT (~0,045 $/год) + балансувальник
застосунку + RDS `db.t4g.micro` (Free Tier) — приблизно 0,35 $/год. Видаляйте ресурси одразу після перевірки.

## Примітки

- RDS сам ротує пароль у Secrets Manager (за замовчуванням раз на 7 днів). Для тривалої роботи
  Secret у Kubernetes варто синхронізувати автоматично (наприклад, External Secrets Operator);
  для демонстрації достатньо повторного `terraform apply`.
- Aurora (`use_aurora = true`) на AWS Free plan недоступна в режимі з власною VPC — див. lesson-db-module.
