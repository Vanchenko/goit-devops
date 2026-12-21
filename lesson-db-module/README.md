# lesson-db-module — універсальний Terraform-модуль баз даних (RDS / Aurora)

Проєкт продовжує lesson-8-9 (VPC, EKS, ECR, Jenkins, Argo CD) і додає модуль **`modules/rds`**,
який одним прапором `use_aurora` створює:

- `use_aurora = false` → одну звичайну **RDS instance** (`aws_db_instance`) — PostgreSQL або MySQL;
- `use_aurora = true` → **Aurora Cluster** (`aws_rds_cluster`) з writer-інстансом
  (і за потреби readers, `aws_rds_cluster_instance`).

В обох випадках модуль автоматично створює **DB Subnet Group**, **Security Group** і
**Parameter Group** з базовими параметрами (`max_connections`, `log_statement`, `work_mem`).

## Структура проєкту

```
lesson-db-module/
├── main.tf                  # провайдери і підключення всіх модулів (у т.ч. module "rds")
├── backend.tf               # стейт у S3, блокування в DynamoDB
├── variables.tf             # змінні кореневого модуля (use_aurora, db_engine, ...)
├── outputs.tf               # виводи всіх модулів (db_endpoint, db_type, ...)
├── terraform.tfvars.example
├── Jenkinsfile, django/     # CI/CD із lesson-8-9
├── screenshots/             # скриншоти перевірки (розділ «Результати»)
├── modules/
│   ├── s3-backend/          # S3 + DynamoDB для стейтів
│   ├── vpc/                 # VPC, публічні/приватні підмережі, IGW, NAT
│   ├── ecr/                 # репозиторій образів
│   ├── eks/                 # кластер EKS + EBS CSI driver
│   ├── rds/                 # ✅ модуль баз даних
│   │   ├── rds.tf           # звичайна RDS instance (use_aurora = false)
│   │   ├── aurora.tf        # Aurora Cluster + інстанси, cluster parameter group (use_aurora = true)
│   │   ├── shared.tf        # спільне: вибір рушія/версії, Subnet Group, Security Group, Parameter Group
│   │   ├── variables.tf     # змінні з типами, описами, дефолтами та валідацією
│   │   └── outputs.tf       # endpoint, reader endpoint, порт, секрет з паролем тощо
│   ├── jenkins/             # Helm-установка Jenkins
│   └── argo_cd/             # Helm-установка Argo CD + Applications
└── charts/django-app/       # Helm-чарт застосунку
```

## Як працює модуль rds

```mermaid
flowchart TB
    V[variables: use_aurora, engine,<br/>engine_version, instance_class, multi_az] --> S
    subgraph S["shared.tf — завжди"]
        E[data aws_rds_engine_version<br/>фактична версія + family]
        SG[aws_db_subnet_group]
        SEC[aws_security_group<br/>+ правила на порт БД]
        PG[aws_db_parameter_group<br/>max_connections, log_statement, work_mem]
    end
    S -->|use_aurora = false| R[rds.tf<br/>aws_db_instance]
    S -->|use_aurora = true| A[aurora.tf<br/>aws_rds_cluster_parameter_group<br/>aws_rds_cluster<br/>aws_rds_cluster_instance × N]
```

- **Рушій.** Задається один раз: `engine = "postgres"` або `"mysql"`.
  Для Aurora модуль сам підставляє `aurora-postgresql` / `aurora-mysql`.
- **Версія.** Достатньо мажорної (`"17"`, `"8.0"`): data source `aws_rds_engine_version`
  знаходить найновішу доступну мінорну версію і її **сімейство parameter group**
  (`postgres17`, `aurora-postgresql17`, `mysql8.0`, `aurora-mysql8.0`), тож при зміні рушія
  чи версії parameter group підлаштовується автоматично. Версією бази керує лише Terraform:
  мінорні автооновлення AWS вимкнені (`auto_minor_version_upgrade = false`), а мажорне оновлення
  виконується тільки з `allow_major_version_upgrade = true` (див. «Оновлення версії рушія»).
- **Клас інстансу.** Якщо не вказано — `db.t4g.micro` для RDS і `db.t4g.medium` для Aurora
  (найменший клас, який підтримує Aurora). `db.serverless` вмикає Aurora Serverless v2.
- **Multi-AZ.** Для RDS — standby-репліка в іншій AZ; для Aurora — другий інстанс (reader).
- **Пароль.** За замовчуванням його генерує RDS і зберігає в **AWS Secrets Manager**
  (`manage_master_user_password = true`) — пароль не потрапляє ні в код, ні в стейт.
- **Parameter Group.** Базовий набір залежить від типу БД; можна повністю замінити змінною `parameters`.

| Параметр | PostgreSQL | MySQL | Призначення |
|---|---|---|---|
| `max_connections` | 100 | 100 | максимум одночасних підключень |
| `log_statement` / `general_log` | `ddl` | `0` | логування DDL-запитів / загального журналу |
| `work_mem` / `sort_buffer_size` | 4096 КБ | 256 КБ | пам'ять на операції сортування та хешування |

## Приклади використання

### Звичайна RDS PostgreSQL (мінімальна конфігурація)

```hcl
module "rds" {
  source = "./modules/rds"

  name       = "lesson-db"
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnet_ids

  allowed_cidr_blocks = [module.vpc.vpc_cidr_block]
}
```

### Aurora PostgreSQL — змінюється один рядок

```hcl
module "rds" {
  source = "./modules/rds"

  name       = "lesson-db"
  use_aurora = true                    # ← Aurora Cluster замість RDS instance

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnet_ids

  allowed_cidr_blocks = [module.vpc.vpc_cidr_block]
}
```

### RDS MySQL 8.0, Multi-AZ, свій клас і параметри

```hcl
module "rds" {
  source = "./modules/rds"

  name           = "shop-db"
  engine         = "mysql"
  engine_version = "8.0"
  instance_class = "db.t4g.small"
  multi_az       = true

  allocated_storage     = 50
  max_allocated_storage = 200

  db_name  = "shop"
  username = "shop_admin"

  vpc_id                     = module.vpc.vpc_id
  subnet_ids                 = module.vpc.private_subnet_ids
  allowed_security_group_ids = [module.eks.cluster_security_group_id]

  parameters = [
    { name = "max_connections", value = "300", apply_method = "immediate" },
    { name = "slow_query_log", value = "1", apply_method = "immediate" },
  ]

  deletion_protection = true
  skip_final_snapshot = false
}
```

### Aurora PostgreSQL Serverless v2 з двома інстансами

```hcl
module "rds" {
  source = "./modules/rds"

  name                  = "analytics-db"
  use_aurora            = true
  instance_class        = "db.serverless"
  aurora_instance_count = 2              # writer + reader

  aurora_serverless_v2_scaling = {
    min_capacity = 0.5
    max_capacity = 4
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnet_ids
}
```

## Змінні модуля rds

| Змінна | Тип | За замовчуванням | Опис |
|---|---|---|---|
| `name` | `string` | — (обов'язкова) | базова назва для ідентифікаторів БД, кластера, груп і тегів |
| `use_aurora` | `bool` | `false` | `true` — Aurora Cluster, `false` — одна RDS instance |
| `engine` | `string` | `"postgres"` | `postgres` або `mysql`; для Aurora — автоматично `aurora-*` |
| `engine_version` | `string` | `"17"` | версія рушія: мажорна (`"17"`) — найновіша мінорна, база оновлюється при виході нової; точна (`"17.12"`) — версія зафіксована |
| `allow_major_version_upgrade` | `bool` | `false` | дозволити мажорне оновлення (17 → 18) при зміні `engine_version` |
| `auto_minor_version_upgrade` | `bool` | `false` | дозволити AWS ставити мінорні оновлення самостійно; `false` — версією керує лише Terraform |
| `parameter_group_family` | `string` | `null` | сімейство parameter group; `null` — визначається автоматично |
| `instance_class` | `string` | `null` | клас інстансу; `null` — `db.t4g.micro` (RDS) / `db.t4g.medium` (Aurora); `db.serverless` — Serverless v2 |
| `multi_az` | `bool` | `false` | RDS: standby в іншій AZ; Aurora: + reader |
| `aurora_instance_count` | `number` | `null` | кількість інстансів Aurora (1–15); `null` — 1 або 2 при `multi_az` |
| `aurora_serverless_v2_scaling` | `object` | `{0.5, 2}` | межі ACU для Aurora Serverless v2 |
| `allocated_storage` | `number` | `20` | диск RDS, ГБ (Aurora масштабує сховище сама) |
| `max_allocated_storage` | `number` | `0` | межа автозбільшення диска RDS, ГБ (`0` — вимкнено) |
| `storage_type` | `string` | `"gp3"` | тип диска RDS |
| `db_name` | `string` | `"appdb"` | назва бази, що створюється при запуску |
| `username` | `string` | `"dbadmin"` | логін головного користувача |
| `manage_master_user_password` | `bool` | `true` | пароль генерує RDS і зберігає в Secrets Manager |
| `password` | `string` (sensitive) | `null` | власний пароль, якщо `manage_master_user_password = false` |
| `port` | `number` | `null` | порт; `null` — 5432 (PostgreSQL) / 3306 (MySQL) |
| `vpc_id` | `string` | — (обов'язкова) | VPC для Security Group |
| `subnet_ids` | `list(string)` | — (обов'язкова) | підмережі для DB Subnet Group (мінімум 2 AZ) |
| `allowed_cidr_blocks` | `list(string)` | `[]` | CIDR, яким відкрито порт БД |
| `allowed_security_group_ids` | `list(string)` | `[]` | Security Group, яким відкрито порт БД |
| `publicly_accessible` | `bool` | `false` | публічна адреса для БД |
| `parameters` | `list(object)` | `null` | параметри DB parameter group; `null` — базовий набір за типом БД |
| `cluster_parameters` | `list(object)` | `[]` | параметри cluster parameter group (Aurora) |
| `backup_retention_period` | `number` | `1` | днів зберігання автоматичних бекапів (для Aurora мінімум 1) |
| `engine_lifecycle_support` | `string` | `"open-source-rds-extended-support-disabled"` | RDS Extended Support після завершення стандартної підтримки версії: вимкнено за замовчуванням; `open-source-rds-extended-support` — увімкнути (платно); `null` — значення AWS |
| `storage_encrypted` | `bool` | `true` | шифрування сховища |
| `deletion_protection` | `bool` | `false` | захист від видалення (у продакшні — `true`) |
| `skip_final_snapshot` | `bool` | `true` | без фінального snapshot при видаленні |
| `apply_immediately` | `bool` | `true` | застосовувати зміни одразу |
| `tags` | `map(string)` | `{}` | додаткові теги |

Змінні мають валідацію: `name` (формат ідентифікатора), `engine` (лише `postgres`/`mysql`),
`subnet_ids` (щонайменше 2), `aurora_instance_count` (1–15), а також перевірку,
що пароль задано, коли `manage_master_user_password = false`.

## Виводи модуля rds

| Вивід | Опис |
|---|---|
| `is_aurora` | що створено: Aurora (`true`) чи RDS (`false`) |
| `engine`, `engine_version` | рушій AWS і фактична версія |
| `endpoint` | адреса для запису (RDS endpoint / writer endpoint Aurora) |
| `reader_endpoint` | адреса для читання (reader endpoint Aurora) |
| `port`, `db_name`, `username` | параметри підключення |
| `master_user_secret_arn` | ARN секрету Secrets Manager із паролем |
| `security_group_id`, `subnet_group_name`, `parameter_group_name`, `cluster_parameter_group_name` | створені допоміжні ресурси |
| `instance_identifiers` | ідентифікатори інстансів |

## Як змінити тип БД, рушій, клас інстансу

У кореневому модулі параметри БД винесені в змінні — їх можна змінити в `terraform.tfvars`
або прямо в командному рядку, не редагуючи код:

| Що змінити | Як |
|---|---|
| RDS → Aurora | `use_aurora = true` |
| PostgreSQL → MySQL | `db_engine = "mysql"`, `db_engine_version = "8.0"` |
| Мінорну версію | автоматично до найновішої в межах мажорної, або зафіксувати точну: `db_engine_version = "17.12"` |
| Мажорну версію | `db_engine_version = "18"` + `db_allow_major_version_upgrade = true` |
| Клас інстансу | `db_instance_class = "db.t4g.small"`; для Aurora — `"db.r7g.large"` або `"db.serverless"` |
| Високу доступність | `db_multi_az = true` |
| Параметри БД | змінна `parameters` модуля (див. приклад MySQL вище) |

```bash
terraform plan  -var use_aurora=true
terraform apply -var db_engine=mysql -var db_engine_version=8.0
```

Перемикання `use_aurora` — це **заміна** бази: Terraform видалить RDS instance і створить
Aurora Cluster (або навпаки). Дані не переносяться — для продакшну спочатку зробіть snapshot,
а в модулі встановіть `deletion_protection = true` і `skip_final_snapshot = false`.

### Оновлення версії рушія

Версія бази і parameter group завжди змінюються разом, одним `terraform apply`:

1. Нове значення `engine_version` → data source повертає нову фактичну версію і її сімейство.
2. Створюється нова parameter group потрібного сімейства (`create_before_destroy`),
   і база одним викликом API отримує нову версію та нову групу; стара група видаляється після цього.

| Оновлення | Що робити | Що відбувається |
|---|---|---|
| Мінорне (17.12 → 17.13) | нічого (при `engine_version = "17"`) або нова точна версія | `plan` показує оновлення `engine_version`, сімейство не змінюється |
| Мажорне (17 → 18) | `engine_version = "18"` і `allow_major_version_upgrade = true` | нова група `postgres18` + оновлення бази; без дозволу AWS відхилить зміну |

Для Aurora при мажорному оновленні кластер також отримує `db_instance_parameter_group_name` —
групу для інстансів нової версії, як вимагає AWS.

```bash
terraform plan  -target=module.vpc -target=module.rds -var db_engine_version=18 -var db_allow_major_version_upgrade=true
```

Мінорні оновлення AWS у вікні обслуговування вимкнені (`auto_minor_version_upgrade = false`),
щоб версія бази завжди збігалася з кодом і `terraform plan` не показував розбіжностей.

## Запуск

Підготовка — як у lesson-8-9: Terraform ≥ 1.5, AWS CLI v2, `aws configure` (регіон `us-west-2`),
IAM-користувач з `AdministratorAccess`.

### Перевірка лише модуля бази (швидко й дешево)

Модулю `rds` потрібна тільки мережа, тому його можна розгорнути без EKS, Jenkins і Argo CD:

```bash
cd lesson-db-module
mv backend.tf backend.tf.disabled          # стейт локально — бакет для бекенду ще не створено
terraform init
terraform validate

# звичайна RDS PostgreSQL (~5–10 хв)
terraform apply -target=module.vpc -target=module.rds
terraform output db_type
terraform output db_endpoint

# перемикання на Aurora: RDS видаляється, створюється Aurora Cluster (~10–15 хв)
terraform apply -target=module.vpc -target=module.rds -var use_aurora=true

# видалення
terraform destroy -target=module.rds -target=module.vpc -var use_aurora=true
mv backend.tf.disabled backend.tf
```

Перевірити створені ресурси:

```bash
aws rds describe-db-instances --query "DBInstances[].[DBInstanceIdentifier,Engine,EngineVersion,DBInstanceClass,DBInstanceStatus]" --output table
aws rds describe-db-clusters  --query "DBClusters[].[DBClusterIdentifier,Engine,EngineVersion,Status]" --output table
aws rds describe-db-parameters --db-parameter-group-name "$(terraform output -raw db_parameter_group)" \
  --query "Parameters[?Source=='user'].[ParameterName,ParameterValue]" --output table
```

### Повне розгортання (VPC, EKS, ECR, RDS, Jenkins, Argo CD)

Як у lesson-8-9 — два проходи, бо провайдери Kubernetes і Helm потребують готового кластера:

```bash
mv backend.tf backend.tf.disabled
terraform init
terraform apply -target=module.s3_backend -target=module.vpc -target=module.ecr -target=module.eks -target=module.rds
terraform apply                                  # Jenkins і Argo CD (потрібен github_token у terraform.tfvars)
mv backend.tf.disabled backend.tf
terraform init -migrate-state
```

Видалення — у зворотному порядку, як описано в README lesson-8-9
(спочатку Argo CD Applications, потім модулі jenkins і argo_cd, потім решта).

> ℹ️ **AWS Free plan і Aurora.** На акаунтах із безкоштовним планом AWS дозволяє створювати Aurora
> лише в режимі *express configuration* (serverless, без прив'язки до власної VPC, Subnet Group і
> Security Group). Звичайний Aurora-кластер у своїй мережі, який створює цей модуль, повертає помилку
> `FreeTierRestrictionError`. Режим `use_aurora = true` перевіряється через `terraform plan`, а для
> розгортання потрібен акаунт із Paid plan. Звичайна RDS (`use_aurora = false`, `db.t4g.micro`)
> працює і на Free plan.

> ⚠️ Вартість: RDS `db.t4g.micro` — у межах Free Tier; Aurora `db.t4g.medium` — близько 0,07 $/год;
> NAT Gateway — 0,045 $/год. Видаляйте ресурси одразу після перевірки.

## Результати

Модуль перевірено в AWS (us-west-2) 20 грудня 2026 року; після перевірки всі ресурси видалено
(`terraform destroy`, 27 ресурсів).

### Режим RDS (`use_aurora = false`) — розгорнуто

| # | Що перевіряється | Скриншот |
|---|---|---|
| 1 | `terraform apply -target=module.vpc -target=module.rds`: 26 ресурсів, `db_engine = postgres 17.12`, пароль у Secrets Manager | [01-rds-apply.jpg](screenshots/01-rds-apply.jpg) |
| 2 | AWS CLI: інстанс `lesson-db` (postgres 17.12, db.t4g.micro, available) і параметри групи: `log_statement = ddl`, `max_connections = 100`, `work_mem = 4096` | [02-rds-cli-instance-parameters.jpg](screenshots/02-rds-cli-instance-parameters.jpg) |
| 3 | Консоль RDS: інстанс Available, шифрування, gp3, Multi-AZ No, БД `django_db`, Master credentials у Secrets Manager | [03-rds-console-instance.jpg](screenshots/03-rds-console-instance.jpg) |
| 4 | **DB Subnet Group**: 3 приватні підмережі в us-west-2a/b/c | [04-db-subnet-group.jpg](screenshots/04-db-subnet-group.jpg) |
| 5 | **Parameter Group** сімейства `postgres17`: три параметри з джерелом Modified | [05-db-parameter-group.jpg](screenshots/05-db-parameter-group.jpg) |
| 6 | **Security Group**: PostgreSQL 5432 лише з CIDR VPC `10.0.0.0/16` | [06-db-security-group.jpg](screenshots/06-db-security-group.jpg) |

### Режим Aurora (`use_aurora = true`)

| # | Що перевіряється | Скриншот |
|---|---|---|
| 7 | Перемикання `-var use_aurora=true`: Terraform видалив RDS instance, створив cluster parameter group і parameter group `aurora-postgresql17`; створення кластера відхилено обмеженням AWS Free plan (`FreeTierRestrictionError`) | [07-aurora-free-plan-error.jpg](screenshots/07-aurora-free-plan-error.jpg) |
| 8 | `terraform plan` для Aurora: `aws_rds_cluster`, `aws_rds_cluster_instance` (writer, db.t4g.medium), `aws_rds_cluster_parameter_group`, `aurora-postgresql 17.12` — 28 ресурсів | [08-aurora-plan.jpg](screenshots/08-aurora-plan.jpg) |

Режим Aurora не розгортався через обмеження безкоштовного плану акаунта (див. примітку в розділі «Запуск»);
на акаунті з Paid plan той самий код створює кластер без змін.
