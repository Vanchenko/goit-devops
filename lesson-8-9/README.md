# lesson-8-9 — CI/CD: Jenkins + Helm + Terraform + Argo CD

Повний CI/CD-процес для Django-застосунку в AWS (регіон `us-west-2`):

1. **Jenkins** (встановлений через Helm і Terraform) запускає pipeline на Kubernetes-агенті:
   **Kaniko** збирає Docker-образ і пушить його в **Amazon ECR**.
2. Той самий pipeline оновлює тег образу у `values.yaml` Helm-чарта в окремому
   **gitops-репозиторії** і пушить коміт у `main`.
3. **Argo CD** (встановлений через Helm і Terraform) стежить за gitops-репозиторієм
   і автоматично синхронізує застосунок у кластері **EKS**.

## Схема CI/CD

```mermaid
flowchart LR
    dev([Розробник]) -->|git push| appRepo[(GitHub<br/>goit-devops<br/>гілка lesson-8-9)]
    subgraph EKS["Кластер EKS"]
        subgraph jenkins["namespace jenkins"]
            J[Jenkins controller] -->|запускає| A[Pod-агент<br/>Kaniko + Git]
        end
        subgraph argocd["namespace argocd"]
            ARGO[Argo CD]
        end
        subgraph django["namespace django"]
            APP[django-app<br/>Deployment, Service,<br/>ConfigMap, HPA]
        end
    end
    appRepo -->|Jenkinsfile + код| A
    A -->|docker push vN| ECR[(Amazon ECR)]
    A -->|commit: image.tag = vN| gitops[(GitHub<br/>goit-devops-gitops<br/>гілка main)]
    gitops -->|стежить за змінами| ARGO
    ARGO -->|helm sync| APP
    ECR -->|docker pull vN| APP
```

## Репозиторії

| Репозиторій | Що містить | Хто змінює |
|---|---|---|
| `goit-devops`, гілка `lesson-8-9` (цей) | Terraform, модулі, Jenkinsfile, код Django (`django/`), вихідний чарт | розробник |
| `goit-devops-gitops`, гілка `main` | `charts/django-app` — чарт, який розгортає Argo CD | Jenkins (тег образу) |

## Структура проєкту

```
lesson-8-9/
├── main.tf                  # провайдери AWS/Kubernetes/Helm і підключення модулів
├── backend.tf               # стейт у S3, блокування в DynamoDB
├── variables.tf             # логін і токен GitHub, адреси репозиторіїв
├── outputs.tf               # виводи всіх модулів (адреси, паролі, команди)
├── terraform.tfvars.example # шаблон змінних (сам terraform.tfvars — у .gitignore)
├── Jenkinsfile              # CI-pipeline: Kaniko → ECR → оновлення gitops-репозиторію
├── django/                  # Django-застосунок із теми 4 (Dockerfile, код)
├── screenshots/             # скриншоти перевірки (розділ «Результати»)
├── modules/
│   ├── s3-backend/          # S3 + DynamoDB для стейтів
│   ├── vpc/                 # VPC, 3 публічні + 3 приватні підмережі, IGW, NAT
│   ├── ecr/                 # репозиторій lesson-8-9-django
│   ├── eks/
│   │   ├── eks.tf                 # кластер, вузли, OIDC-провайдер (IRSA)
│   │   ├── aws_ebs_csi_driver.tf  # аддон EBS CSI driver з IAM-роллю
│   │   ├── variables.tf
│   │   └── outputs.tf
│   ├── jenkins/
│   │   ├── jenkins.tf       # IAM-роль для ECR, StorageClass gp3, секрет GitHub, helm_release
│   │   ├── values.yaml      # конфігурація чарта + JCasC (креденшели, змінні, job)
│   │   ├── variables.tf
│   │   ├── providers.tf
│   │   └── outputs.tf       # адреса, логін і пароль
│   └── argo_cd/
│       ├── argo_cd.tf       # helm_release Argo CD + helm_release локального чарта applications
│       ├── values.yaml      # конфігурація Argo CD
│       ├── variables.tf
│       ├── providers.tf
│       ├── outputs.tf       # команди для адреси та пароля admin
│       └── charts/          # Helm-чарт, що створює Application і repository
│           ├── Chart.yaml
│           ├── values.yaml
│           └── templates/
│               ├── application.yaml
│               └── repository.yaml
└── charts/
    └── django-app/          # Helm-чарт застосунку (копія лежить у gitops-репозиторії)
```

У структурі із завдання файл модуля Argo CD названо `jenkins.tf` (схоже на описку);
тут він називається `argo_cd.tf`, щоб не плутати з модулем Jenkins.

## Модулі

### eks

Кластер `lesson-8-9-eks`, 2 вузли `c7i-flex.large` (2 vCPU / 4 ГБ, до 29 подів на вузол,
доступні на AWS Free plan) у приватних підмережах.
Додатково до lesson-7:

- **OIDC-провайдер** — дає подам IAM-ролі через ServiceAccount (IRSA);
- **EBS CSI driver** (`aws_ebs_csi_driver.tf`) — аддон EKS із власною IAM-роллю,
  створює диски EBS для PersistentVolume (потрібен Jenkins).

### jenkins

| Ресурс | Призначення |
|---|---|
| `aws_iam_role.jenkins` + `AmazonEC2ContainerRegistryPowerUser` | роль для ServiceAccount `jenkins/jenkins`: агенти пушать образи в ECR без ключів доступу |
| `kubernetes_storage_class_v1.gp3` | StorageClass за замовчуванням для дисків EBS |
| `kubernetes_secret_v1.github` | токен GitHub для push у gitops-репозиторій |
| `random_password.admin` | пароль адміністратора Jenkins |
| `helm_release.jenkins` | чарт `jenkins/jenkins`: LoadBalancer, диск 8 ГБ, плагіни, JCasC |

Через **JCasC** (`values.yaml`) Jenkins одразу після старту має:

- креденшел `github-token` (логін + токен із Secret);
- глобальні змінні `ECR_REPOSITORY` і `GITOPS_REPO`;
- pipeline-job `django-ci`, що бере `lesson-8-9/Jenkinsfile` з гілки `lesson-8-9`.

### argo_cd

| Ресурс | Призначення |
|---|---|
| `helm_release.argo_cd` | чарт `argo/argo-cd`: UI через LoadBalancer (HTTP), без dex і notifications |
| `helm_release.argo_apps` | локальний чарт `charts/`: Secret-репозиторій і два Application |

Applications (`templates/application.yaml`), обидва з `automated: {prune, selfHeal}`:

- **django-app** — чарт `charts/django-app` з гілки `main` gitops-репозиторію → namespace `django`;
- **metrics-server** — чарт із Helm-репозиторію kubernetes-sigs → `kube-system` (потрібен для HPA).

## Jenkinsfile

Pod-агент із двома контейнерами (`serviceAccountName: jenkins`, IRSA):

| Етап | Контейнер | Дія |
|---|---|---|
| Build & Push image | `kaniko` | збирає `django/Dockerfile`, пушить `ECR:vN` і `ECR:latest` |
| Update tag in gitops repo | `git` | клонує gitops-репозиторій, оновлює `image.repository` і `image.tag: "vN"`, комітить і пушить у `main` |

`N` — номер збирання Jenkins.

## Підготовка

1. **Інструменти** (на машині, звідки запускається Terraform): Terraform ≥ 1.5, AWS CLI v2, `kubectl`, `helm`.
2. **AWS**: `aws configure` (регіон `us-west-2`), IAM-користувач з `AdministratorAccess`
   (модулі створюють IAM-ролі та OIDC-провайдер).
3. **Gitops-репозиторій**: створіть на GitHub публічний репозиторій `goit-devops-gitops`
   і запуште в `main` папку `charts/django-app` (див. його README).
4. **GitHub-токен**: Settings → Developer settings → Fine-grained tokens → Generate:
   доступ лише до `goit-devops-gitops`, Permissions → Contents: **Read and write**.
5. **Змінні Terraform**:
   ```bash
   cp terraform.tfvars.example terraform.tfvars   # вписати логін і токен
   ```

> ⚠️ Вартість: EKS (~0,10 $/год) + 2 × c7i-flex.large (~0,17 $/год) + NAT + три балансувальники
> (Jenkins, Argo CD, застосунок) — разом приблизно 0,40 $/год. Видаляйте все одразу після перевірки.

## Як застосувати Terraform

Провайдери Kubernetes і Helm підключаються до кластера, якого ще немає, тому розгортання
йде у два проходи, а бакет для стейтів, як і раніше, створюється з локальним стейтом.

```bash
cd lesson-8-9
mv backend.tf backend.tf.disabled
terraform init

# 1-й прохід: мережа, ECR, кластер EKS з EBS CSI driver (15–20 хв)
terraform apply -target=module.s3_backend -target=module.vpc -target=module.ecr -target=module.eks

# 2-й прохід: Jenkins і Argo CD (5–10 хв)
terraform apply

# стейт → S3
mv backend.tf.disabled backend.tf
terraform init -migrate-state

aws eks update-kubeconfig --region us-west-2 --name lesson-8-9-eks
kubectl get nodes
kubectl get pods -n jenkins
kubectl get pods -n argocd
```

## Як перевірити Jenkins job

```bash
eval "$(terraform output -raw jenkins_url_command)"; echo      # адреса балансувальника
terraform output -raw jenkins_admin_password; echo              # пароль користувача admin
```

1. Відкрийте `http://<адреса>:8080`, увійдіть як `admin`.
2. Job **django-ci** вже створений (JCasC) → **Build Now**.
3. У **Console Output** видно: запуск pod-агента, збирання Kaniko,
   `Pushed …/lesson-8-9-django:vN`, коміт і `git push` у gitops-репозиторій.
4. Перевірка результату:
   ```bash
   aws ecr describe-images --repository-name lesson-8-9-django --region us-west-2 \
     --query "imageDetails[].imageTags" --output text      # vN і latest
   ```
   На GitHub у `goit-devops-gitops` з'являється коміт `ci: django-app image vN …`
   зі зміненим `charts/django-app/values.yaml`.

## Як побачити результат в Argo CD

```bash
eval "$(terraform output -raw argocd_url_command)"; echo
eval "$(terraform output -raw argocd_admin_password_command)"; echo
```

1. Відкрийте `http://<адреса>`, увійдіть як `admin` з паролем вище.
2. Застосунок **django-app** — статус **Synced / Healthy**, у дереві ресурсів:
   Deployment, ReplicaSet, поди, Service, ConfigMap, HPA, PostgreSQL.
   До першого збирання Jenkins поди Django в стані `ImagePullBackOff` — образу ще немає в ECR.
3. Після кожного успішного job Argo CD протягом ~3 хвилин підхоплює новий коміт
   (або одразу — кнопка **Refresh**) і розгортає образ `vN`:
   ```bash
   kubectl -n django get deploy django-app -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
   kubectl -n django get svc django-app       # EXTERNAL-IP — адреса застосунку
   ```

## Видалення

Застосунок і його балансувальник створює Argo CD, а не Terraform, тому порядок важливий:

```bash
# 1. Видалити Applications — Argo CD прибере ресурси застосунку і його LoadBalancer
kubectl -n argocd delete application django-app metrics-server

# 2. Видалити Jenkins і Argo CD (їхні балансувальники та диск Jenkins)
terraform destroy -target=module.argo_cd -target=module.jenkins

# 3. Через 1–2 хвилини в EC2 → Load Balancers має бути порожньо, далі — решта
mv backend.tf backend.tf.disabled
terraform init -migrate-state
terraform destroy
mv backend.tf.disabled backend.tf
```

## Примітки

- Kaniko збирає образ без Docker-демона, тому агенту не потрібен привілейований режим.
- Доступ до ECR — через IAM-роль ServiceAccount (IRSA), ключі AWS у Jenkins не зберігаються.
- Токен GitHub передається через `terraform.tfvars` → Kubernetes Secret → JCasC і не потрапляє в Git.
- Пароль бази в ConfigMap чарта — навчальне спрощення (як у lesson-7).

## Результати

Повний цикл перевірено в AWS (us-west-2) 8 грудня 2026 року; після перевірки всі ресурси видалено
(`terraform destroy`, 50 ресурсів).

### Terraform: інфраструктура, Jenkins, Argo CD

| # | Що перевіряється | Скриншот |
|---|---|---|
| 1 | 1-й прохід: VPC, ECR, EKS з EBS CSI driver — 41 ресурс | [01-terraform-apply-infra.png](screenshots/01-terraform-apply-infra.png) |
| 2 | 2-й прохід: Helm-релізи Jenkins, Argo CD і Applications — 9 ресурсів | [02-terraform-apply-jenkins-argocd.png](screenshots/02-terraform-apply-jenkins-argocd.png) |

### CI: Jenkins pipeline

| # | Що перевіряється | Скриншот |
|---|---|---|
| 3 | Job `django-ci` створено автоматично через JCasC | [03-jenkins-job-created.png](screenshots/03-jenkins-job-created.png) |
| 4 | Jenkinsfile взято з гілки `lesson-8-9`, запущено pod-агент із контейнерами `kaniko`, `git`, `jnlp` | [04-jenkins-build-agent-pod.png](screenshots/04-jenkins-build-agent-pod.png) |
| 5 | Тег оновлено у `values.yaml`, коміт запушено в `main` gitops-репозиторію, `Finished: SUCCESS` | [05-jenkins-build-success.png](screenshots/05-jenkins-build-success.png) |
| 6 | Дві успішні збірки job (#1 → `v1`, #2 → `v2`) | [06-jenkins-job-builds.png](screenshots/06-jenkins-job-builds.png) |
| 7 | Образи `v1` і `v2, latest` в ECR, поле Last pulled — образи завантажено кластером | [07-ecr-images.png](screenshots/07-ecr-images.png) |
| 8 | Коміт `ci: django-app image v1 (Jenkins build 1)` від Jenkins CI у `goit-devops-gitops` | [08-gitops-commit-by-jenkins.png](screenshots/08-gitops-commit-by-jenkins.png) |

### CD: Argo CD

| # | Що перевіряється | Скриншот |
|---|---|---|
| 9 | Applications `django-app` і `metrics-server` — Synced / Healthy | [09-argocd-applications.png](screenshots/09-argocd-applications.png) |
| 10 | Усі ресурси застосунків синхронізовані (15 × Synced / Healthy) | [10-argocd-resources.png](screenshots/10-argocd-resources.png) |
| 11 | Дерево `django-app`: Synced до коміту Jenkins, Auto sync is enabled, нова ReplicaSet з образом `v1` | [11-argocd-app-tree.png](screenshots/11-argocd-app-tree.png) |
| 12 | `kubectl`: Applications, поди, образ `lesson-8-9-django:v1`, Service LoadBalancer | [12-kubectl-check.png](screenshots/12-kubectl-check.png) |
| 13 | Застосунок відкривається з публічної адреси, підключення до PostgreSQL працює | [13-app-in-browser.png](screenshots/13-app-in-browser.png) |
| 14 | History and Rollback: автоматичні синхронізації `7162a73` → `v1` → `v2`, «Initiated by: automated sync policy» | [14-argocd-history-v1-v2.png](screenshots/14-argocd-history-v1-v2.png) |
