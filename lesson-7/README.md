# lesson-7 — Kubernetes (EKS) + ECR + Helm

Terraform-проєкт розгортає в AWS (регіон `us-west-2`) кластер Kubernetes у власній VPC, ECR-репозиторій
для образу Django-застосунку з теми 4, а Helm-чарт запускає цей застосунок у кластері
з автомасштабуванням.

## Структура проєкту

```
lesson-7/
├── main.tf                 # провайдер AWS і підключення модулів
├── backend.tf              # стейт у S3, блокування в DynamoDB
├── outputs.tf              # виведення з усіх модулів
├── modules/
│   ├── s3-backend/         # S3-бакет і таблиця DynamoDB для стейтів
│   ├── vpc/                # VPC, 3 публічні + 3 приватні підмережі, IGW, NAT, маршрути
│   ├── ecr/                # ECR-репозиторій lesson-7-django
│   └── eks/                # кластер EKS, група вузлів, IAM-ролі
│       ├── eks.tf
│       ├── variables.tf
│       └── outputs.tf
└── charts/
    └── django-app/
        ├── Chart.yaml
        ├── values.yaml     # образ, сервіс, ресурси, HPA, змінні для ConfigMap
        └── templates/
            ├── deployment.yaml
            ├── service.yaml
            ├── configmap.yaml
            ├── hpa.yaml
            └── postgres.yaml   # PostgreSQL для Django всередині кластера
```

## Модулі Terraform

### eks

| Ресурс | Призначення |
|---|---|
| `aws_iam_role.cluster` + `AmazonEKSClusterPolicy` | роль, від імені якої EKS керує ресурсами AWS |
| `aws_eks_cluster` | кластер `lesson-7-eks` у публічних і приватних підмережах VPC; доступ через EKS Access Entries — користувач, що створив кластер, одразу є адміністратором |
| `aws_iam_role.node` + 3 політики | роль вузлів: робота з EKS, мережевий плагін VPC CNI, читання образів з ECR |
| `aws_eks_node_group` | 2 вузли `t3.small` (до 3) у приватних підмережах, вихід в інтернет — через NAT |

Виведення: `cluster_name`, `cluster_endpoint`, `cluster_version`, `cluster_arn`, `node_group_name` та ін.

### ecr

Репозиторій `lesson-7-django`: сканування образів при push, шифрування AES-256, політика доступу
лише для поточного облікового запису, lifecycle-політика (10 останніх образів).
Виведення: `repository_url`.

### vpc і s3-backend

Ті самі модулі, що й у lesson-5. До підмереж VPC додано теги `kubernetes.io/role/elb` та
`kubernetes.io/role/internal-elb` — за ними Kubernetes обирає підмережі для балансувальника
Service типу LoadBalancer.

## Helm-чарт django-app

| Шаблон | Що створює |
|---|---|
| `configmap.yaml` | ConfigMap зі змінними середовища з теми 4 (`DJANGO_*`, `POSTGRES_*`), значення — з `values.yaml` |
| `deployment.yaml` | Deployment з образом Django з ECR; змінні підключені через `envFrom` → ConfigMap; init-контейнер чекає на PostgreSQL |
| `service.yaml` | Service типу **LoadBalancer** — публічна адреса, порт 80 → 8000 |
| `hpa.yaml` | HorizontalPodAutoscaler: **від 2 до 6 подів**, ціль — **70 % CPU** |
| `postgres.yaml` | PostgreSQL 17 (Deployment + Service), щоб застосунок працював у кластері так само, як у docker-compose |

Основні параметри `values.yaml`: `image.repository`, `image.tag`, `service.type`, `service.port`,
`resources`, `autoscaling.*`, `config.*` (вміст ConfigMap), `postgres.enabled`.

## Передумови

- Terraform ≥ 1.5, AWS CLI v2, `kubectl`, `helm` 3, Docker;
- `aws configure` (регіон `us-west-2`);
- IAM-користувач з правами на EKS, EC2, IAM (створення ролей), ECR, S3, DynamoDB —
  для навчального акаунта найпростіше призначити `AdministratorAccess`;
- тип вузлів `t3.small`: він доступний на AWS Free plan і вміщує до 11 подів на вузол
  (`t3.micro` вміщує лише 4 — замало навіть для системних подів).

> ⚠️ Вартість: кластер EKS (~0,10 $/год), два вузли t3.small, NAT Gateway та балансувальник —
> разом приблизно 0,23 $/год. Видаляйте все одразу після перевірки (розділ «Видалення»).

## Розгортання

### 1. Інфраструктура (Terraform)

Бакет для стейтів створює цей самий проєкт, тому перший запуск — з локальним стейтом
(детально — у README lesson-5):

```bash
cd lesson-7
mv backend.tf backend.tf.disabled
terraform init
terraform plan
terraform apply                      # 15–20 хвилин, найдовше створюється кластер
mv backend.tf.disabled backend.tf
terraform init -migrate-state        # переносимо стейт у S3
```

### 2. Доступ до кластера через kubectl

```bash
aws eks update-kubeconfig --region us-west-2 --name lesson-7-eks
kubectl get nodes                    # 2 вузли у статусі Ready
```

### 3. Metrics Server (потрібен для HPA)

```bash
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
kubectl top nodes                    # через хвилину показує завантаження CPU/RAM
```

### 4. Образ Django → ECR

Образ збирається з проєкту теми 4 (гілка `lesson-4`):

```bash
ECR_URL=$(terraform output -raw ecr_repository_url)

aws ecr get-login-password --region us-west-2 \
  | docker login --username AWS --password-stdin "${ECR_URL%%/*}"

git clone -b lesson-4 https://github.com/Vanchenko/goit-devops.git /tmp/lesson-4
docker build -t "$ECR_URL:v1" /tmp/lesson-4
docker push "$ECR_URL:v1"

aws ecr describe-images --repository-name lesson-7-django --region us-west-2
```

### 5. Встановлення застосунку через Helm

```bash
helm lint charts/django-app
helm upgrade --install django-app charts/django-app --set image.repository="$ECR_URL"

kubectl get pods,svc,hpa,configmap
kubectl get svc django-app -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'; echo
```

Через 2–3 хвилини (поки DNS балансувальника стане доступним) застосунок відкривається
за адресою `http://<hostname>`.

Перевірка, що ConfigMap підключено:

```bash
kubectl describe configmap django-app-config
kubectl exec deploy/django-app -- env | grep -E 'DJANGO|POSTGRES'
```

### 6. Перевірка HPA

```bash
# генератор навантаження — нескінченні запити до сервісу
kubectl run load-generator --rm -it --image=busybox:1.36 --restart=Never -- \
  /bin/sh -c "while true; do wget -q -O- http://django-app > /dev/null; done"

# в іншому терміналі
kubectl get hpa django-app -w        # TARGETS > 70% → REPLICAS зростає до 6
```

Після зупинки генератора (Ctrl+C) HPA приблизно за 5 хвилин повертає кількість подів до 2.

## Видалення

Спочатку видаляємо Helm-реліз — разом із ним AWS видаляє балансувальник.
Інакше він залишиться у VPC і `terraform destroy` не зможе її видалити.

```bash
helm uninstall django-app
kubectl get svc                      # сервісу django-app більше немає

mv backend.tf backend.tf.disabled
terraform init -migrate-state        # стейт із S3 → локально
terraform destroy
mv backend.tf.disabled backend.tf
```

## Примітки

- Пароль бази в ConfigMap — спрощення для навчального проєкту, як вимагає завдання.
  У продакшні такі значення зберігають у Secret або AWS Secrets Manager.
- PostgreSQL у кластері використовує `emptyDir`: дані зникають після перезапуску пода бази.
  Для реального застосування — PersistentVolume або Amazon RDS (`postgres.enabled: false`, `postgres.host: <endpoint>`).
- На головній сторінці застосунку напис «запит прийшов напряму в Django» очікуваний:
  у кластері Nginx не використовується, запити йдуть LoadBalancer → Service → под Django.
- У виводі `env` усередині пода (скриншот 6), крім змінних із ConfigMap, є змінні на кшталт
  `DJANGO_APP_SERVICE_HOST` — їх Kubernetes автоматично додає для кожного Service у namespace.
- Бонусне завдання (Ingress + TLS) не виконувалось — немає власного домену.

## Результати

Розгортання перевірено в AWS (us-west-2) 6 грудня 2026 року; після перевірки всі ресурси видалено
(`terraform destroy` — 37 ресурсів).

| # | Що перевіряється | Скриншот |
|---|---|---|
| 1 | Кластер EKS створено через Terraform: 2 вузли в статусі Ready, працює Metrics Server | [01-eks-nodes-metrics.png](screenshots/01-eks-nodes-metrics.png) |
| 2 | Збирання Docker-образу Django і завантаження в ECR | [02-docker-build-push-ecr.png](screenshots/02-docker-build-push-ecr.png) |
| 3 | Образ із тегом `v1` у репозиторії ECR (AWS CLI) | [03-ecr-describe-images.png](screenshots/03-ecr-describe-images.png) |
| 4 | Helm-реліз встановлено: поди, Service типу LoadBalancer із зовнішньою адресою, HPA, ConfigMap | [04-helm-install-resources.png](screenshots/04-helm-install-resources.png) |
| 5 | Застосунок відкривається з публічної адреси балансувальника, підключення до PostgreSQL працює | [05-app-in-browser.png](screenshots/05-app-in-browser.png) |
| 6 | Змінні середовища з ConfigMap усередині пода Django | [06-configmap-env.png](screenshots/06-configmap-env.png) |
| 7 | HPA під навантаженням: CPU до 263 % від цілі 70 %, масштабування 2 → 3 → 6 подів | [07-hpa-scaling.png](screenshots/07-hpa-scaling.png) |
| 8 | Репозиторій `lesson-7-django` у консолі ECR (поле Last pulled — образ завантажено кластером) | [08-ecr-console.png](screenshots/08-ecr-console.png) |
| 9 | Кластер `lesson-7-eks` у консолі EKS: статус Active, Kubernetes 1.37 | [09-eks-console.png](screenshots/09-eks-console.png) |
