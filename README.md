# ABIS

ABIS — корпоративный сайт, предназначенный для представления компании, её товарных групп, производителей, клиентов и контактной информации, а также для приёма обращений посетителей.

Контент управляется через Django Admin. Заявки сохраняются в PostgreSQL, а отправка уведомлений выполняется асинхронно, с повторными попытками при временных сбоях инфраструктуры.

## Содержание

- [Технологический стек](#технологический-стек)
- [Архитектура](#архитектура)
- [Установка и переменные окружения](#установка-и-переменные-окружения)
- [Локальная разработка](#локальная-разработка)
- [Production-like окружение](#production-like-окружение)
- [Тестирование](#тестирование)
- [Резервное копирование и восстановление](#резервное-копирование-и-восстановление)
- [Структура проекта](#структура-проекта)

## Технологический стек

| Компонент | Технология |
|-----------|------------|
| Backend | Python 3.12, Django 6.1, Django ORM |
| База данных | PostgreSQL 16, psycopg2 |
| Кэш и сессии | Redis 7, django-redis |
| Фоновые задачи | Celery 5.6, Celery Beat, django-celery-results |
| Frontend | Django Templates, HTML, SCSS, JavaScript, HTMX, Alpine.js |
| Сборка frontend | Node.js 22, Vite 8, npm, django-vite |
| HTTP-сервер | Gunicorn, Nginx |
| Уведомления | SMTP через Django |
| Инфраструктура | Docker, Docker Compose, Bash, rsync, SHA-256; Certbot для ACME |
| Тестирование | pytest, pytest-django, pytest-mock |

Версии зависимостей зафиксированы в [pyproject.toml](pyproject.toml), [poetry.lock](poetry.lock), [package.json](package.json) и [package-lock.json](package-lock.json). Python- и Node.js-зависимости устанавливаются при сборке контейнеров.

## Архитектура

Приложение представляет собой серверный Django-монолит с отдельными процессами фоновой обработки.

```mermaid
flowchart LR
    B["Браузер"] --> N["Nginx"]
    N --> W["Gunicorn / Django"]
    N --> M["Static / Media"]
    W --> DB["PostgreSQL"]
    W --> R["Redis"]
    R --> C["Celery Worker"]
    C --> DB
    C --> SMTP["SMTP"]
    BEAT["Celery Beat"] --> R
```

| Сервис | Назначение |
|--------|-----------|
| `web` | HTTP-приложение: отображение страниц, валидация и сохранение заявок, Django Admin |
| `db` | Хранение контента, заявок и их статусов, результатов Celery |
| `redis` | Брокер Celery, кэш Django и сессии |
| `celery` | Асинхронная обработка заявок и отправка писем |
| `celery-beat` | Периодический запуск восстановления зависших задач и повторной отправки ожидающих заявок |
| `nginx` | Reverse proxy, выдача static/media, ограничение частоты запросов |
| `frontend-build`, `vite` | Сборка ресурсов и dev-сервер в окружении разработки |
| `migrate` | Одноразовый сервис применения миграций в production-like окружении |

### Обработка заявки

1. Посетитель отправляет форму на `POST /feedback/`.
2. Django проверяет данные и согласие на обработку персональных данных.
3. Валидная заявка сохраняется в PostgreSQL в статусе `pending`. Постановка задачи в Celery происходит через `transaction.on_commit`, после фиксации транзакции.
4. Воркер захватывает заявку через блокировку строки PostgreSQL, увеличивает счётчик попыток, устанавливает UUID-токен и срок обработки (5 минут).
5. При успешной отправке уведомления администратору заявка получает статус `sent`. Если указан email посетителя, дополнительно отправляется подтверждение. Ошибка клиентского письма не переводит уже отправленную заявку обратно в очередь.
6. При временной ошибке назначается следующая попытка через 5, 15, 60 или 360 минут в зависимости от номера попытки. После пяти неудачных попыток заявка получает статус `failed`.
7. Celery Beat каждые 30 секунд инициирует поиск зависших заявок и заявок, доступных для повторной отправки.

```mermaid
stateDiagram-v2
    [*] --> pending
    pending --> processing: Захват заявки
    processing --> sent: Уведомление отправлено
    processing --> pending: Ошибка / истечение срока, есть попытки
    processing --> failed: Лимит попыток исчерпан
    sent --> [*]
    failed --> [*]
```

PostgreSQL является источником состояния заявок. Если Redis временно недоступен, сохранённая заявка может быть отправлена позднее. Токен обработки защищает от завершения чужой или устаревшей попытки. При этом SMTP и PostgreSQL не образуют единую атомарную транзакцию, поэтому строго однократная доставка писем не гарантируется.

### HTTP-маршруты

| Метод и путь | Назначение |
|--------------|-----------|
| GET `/` | Главная страница |
| POST `/feedback/` | Отправка формы; HTML-фрагмент для HTMX |
| GET `/health/` | Liveness-проверка, JSON `{"status":"ok"}` |
| `/admin/` | Административная панель |

`/health/` проверяет работу HTTP-приложения, но не готовность PostgreSQL, Redis или SMTP. Nginx ограничивает форму до 6 запросов в минуту, POST-запросы к странице входа — до 5 в минуту; burst равен 2, превышение возвращает HTTP 429. Запросы GET к странице входа не расходуют её POST-лимит.

## Установка и переменные окружения

### Требования

- Git, Docker Engine и современный Docker Compose (команда `docker compose`).
- Свободные порты 80 (HTTP), 5173 (Vite при разработке), 443 (локальный HTTPS).
- Для скриптов backup/restore рекомендуется Linux с Bash, GNU coreutils, findutils, util-linux (`flock`), tar, gzip, rsync, OpenSSL и curl.
- Для локального доверенного HTTPS опционально установите mkcert.
- Доступ к Docker Registry и репозиториям зависимостей для первоначальной сборки.

Python, Poetry, PostgreSQL, Redis и Node.js на хост устанавливать не требуется.

### Подготовка репозитория

```bash
git clone https://github.com/MaxHazip/abis.git
cd abis
cp .env.example .env
chmod 600 .env
```

Создайте секретный ключ Django и пароль PostgreSQL (две независимые случайные строки):

```bash
openssl rand -hex 32
openssl rand -hex 32
```

Отредактируйте `.env`. Ниже — конфигурация для первого локального запуска через HTTP. Замените значения в угловых скобках на сгенерированные строки, не оставляя сами скобки.

```dotenv
SECRET_KEY=<random-django-secret>
DEBUG=True
ALLOWED_HOSTS=localhost,127.0.0.1

POSTGRES_DB=abis
POSTGRES_USER=abis
POSTGRES_PASSWORD=<random-db-password>
POSTGRES_URL=postgres://abis:<random-db-password>@db:5432/abis

REDIS_URL=redis://redis:6379/1
CELERY_BROKER_URL=redis://redis:6379/0

EMAIL_HOST=127.0.0.1
EMAIL_PORT=1
EMAIL_USE_SSL=False
EMAIL_USE_TLS=False
EMAIL_HOST_USER=dev@example.invalid
EMAIL_HOST_PASSWORD=
DEFAULT_FROM_EMAIL=dev@example.invalid
EMAIL_TIMEOUT=20

CSRF_TRUSTED_ORIGINS=http://localhost,http://127.0.0.1
SESSION_COOKIE_SECURE=False
CSRF_COOKIE_SECURE=False
SECURE_SSL_REDIRECT=False
SECURE_HSTS_SECONDS=0
SECURE_HSTS_INCLUDE_SUBDOMAINS=False
SECURE_HSTS_PRELOAD=False
```

В примере SMTP намеренно недоступен: так можно запустить сайт без реального аккаунта почты и случайной отправки писем. Заявки будут сохраняться, но отправка не завершится успешно, пока не настроен тестовый SMTP.

| Переменная | Назначение |
|------------|-----------|
| `SECRET_KEY` | Секрет Django, уникальный для окружения |
| `DEBUG` | Отладочный режим и подключение Vite dev server |
| `ALLOWED_HOSTS` | Разрешённые хосты через запятую, без схемы; localhost необходим также внутреннему healthcheck production-like стека |
| `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | Параметры инициализации PostgreSQL |
| `POSTGRES_URL` | Строка подключения Django; имя хоста внутри Compose — db, пароль должен совпадать с POSTGRES_PASSWORD |
| `REDIS_URL` | Кэш и сессии Django, Redis DB 1 |
| `CELERY_BROKER_URL` | Брокер Celery, Redis DB 0 |
| `EMAIL_HOST`, `EMAIL_PORT` | SMTP-сервер и порт |
| `EMAIL_USE_SSL`, `EMAIL_USE_TLS` | Режим SMTP: не включать оба одновременно |
| `EMAIL_HOST_USER`, `EMAIL_HOST_PASSWORD` | Логин и пароль приложения SMTP |
| `DEFAULT_FROM_EMAIL` | Адрес отправителя; используется и как резервный получатель административных уведомлений |
| `EMAIL_TIMEOUT` | Тайм-аут SMTP в секундах |
| `CSRF_TRUSTED_ORIGINS` | Доверенные origins со схемой, через запятую |
| `SESSION_COOKIE_SECURE`, `CSRF_COOKIE_SECURE` | Передача cookie только по HTTPS |
| `SECURE_SSL_REDIRECT` | Перенаправление HTTP на HTTPS в Django |
| `SECURE_HSTS_SECONDS`, `SECURE_HSTS_INCLUDE_SUBDOMAINS`, `SECURE_HSTS_PRELOAD` | Настройки HSTS; применять на целевом домене после проверки HTTPS |
| `RESTORE_POSTGRES_PASSWORD` | Отдельный пароль только для стенда восстановления; не используется рабочим приложением |

При наличии специальных символов в пароле PostgreSQL их необходимо URL-кодировать в POSTGRES_URL. Изменение POSTGRES_PASSWORD в .env не меняет автоматически пароль пользователя уже существующего PostgreSQL volume.

Для проверки доставки укажите свои тестовые SMTP-учётные данные (например, порт 465 с SSL либо 587 с TLS, в соответствии с настройками провайдера). В Django Admin обязательно измените email в разделе «Контакты» на контролируемый тестовый адрес **до отправки заявок**. Административный получатель определяется по `Contacts.email`, а не только по DEFAULT_FROM_EMAIL. Используйте только тестовые данные посетителей.

Не добавляйте .env, реальные пароли, TLS-ключи, резервные копии и пользовательские медиафайлы в Git. В публичный репозиторий и логи не должны попадать персональные данные заявок.

## Локальная разработка

Из корня проекта:

```bash
docker compose -f docker-compose.yml up -d --build
docker compose -f docker-compose.yml ps -a
docker compose -f docker-compose.yml logs --tail=100 web
```

Compose собирает backend, устанавливает frontend-зависимости через `npm ci`, собирает Vite и запускает сервисы. Web применяет миграции и собирает static. Исходники подключены bind mount, Vite отслеживает изменения.

Создайте администратора после запуска web:

```bash
docker compose -f docker-compose.yml exec web python manage.py createsuperuser
```

- Сайт: http://localhost/
- Админ-панель: http://localhost/admin/
- Health: http://localhost/health/
- Vite dev server: http://localhost:5173/

Новая БД не содержит готовых пользовательских записей и загруженных media. Наполните контент через админку: настройки сайта, контакты (сначала тестовый email), товарные группы, производителей, клиентов и слайды. Рабочие дампы и media в репозиторий не входят.

После изменения моделей:

```bash
docker compose -f docker-compose.yml exec web python manage.py makemigrations
docker compose -f docker-compose.yml exec web python manage.py migrate
```

Миграции нужно коммитить вместе с изменениями моделей. При изменении Python-кода фоновых задач перезапустите worker/beat, при изменении зависимостей пересоберите образ.

```bash
docker compose -f docker-compose.yml restart web celery celery-beat
docker compose -f docker-compose.yml down
```

`down` сохраняет именованные volumes. Не добавляйте `-v`, если хотите сохранить БД и media. Dev Compose публикует 80 и 5173 на хосте: используйте только в доверенной среде, не как публичный production.

## Production-like окружение

`Dockerfile.prod` использует многостадийную сборку: ресурсы Vite собираются в Node.js, затем копируются в Python-образ. Web, migrate, Worker и Beat используют один образ `abis:production`. Python-процессы работают от непривилегированного пользователя с UID/GID 10001; статика, media и состояние Beat находятся в именованных volumes.

Не запускайте dev и production-like стек одновременно: у них пересекаются фиксированные имена контейнеров и порты. Перед переключением остановите предыдущий стек его исходным Compose-файлом. По умолчанию оба стека из одной директории могут использовать одни и те же именованные volumes. Для полностью независимых данных используйте разные имена проектов или отдельную копию проекта, учитывая фиксированные имена контейнеров.

### HTTP-запуск

Установите в .env `DEBUG=False`, оставьте настройки Secure cookie, SSL redirect и HSTS выключенными для HTTP. Затем:

```bash
docker compose -f docker-compose.prod.yml build web
docker compose -f docker-compose.prod.yml up -d
docker compose -f docker-compose.prod.yml ps -a
```

Сайт доступен на http://localhost/. Nginx публикуется только на 127.0.0.1:80. PostgreSQL, Redis и Gunicorn наружу не публикуются.

Ожидается: `migrate` завершился с кодом 0, db/redis/web healthy, nginx/celery/celery-beat запущены.

### Локальный HTTPS

Установите mkcert средствами вашей ОС и создайте отдельный локальный сертификат:

```bash
mkdir -p nginx/certs nginx/acme-webroot
mkcert -install
mkcert -cert-file nginx/certs/localhost.crt \
    -key-file nginx/certs/localhost.key localhost 127.0.0.1 ::1
```

Храните закрытый ключ локально. В .env измените:

```dotenv
DEBUG=False
ALLOWED_HOSTS=localhost,127.0.0.1
CSRF_TRUSTED_ORIGINS=https://localhost
SESSION_COOKIE_SECURE=True
CSRF_COOKIE_SECURE=True
SECURE_SSL_REDIRECT=True
SECURE_HSTS_SECONDS=0
SECURE_HSTS_INCLUDE_SUBDOMAINS=False
SECURE_HSTS_PRELOAD=False
```

Запуск:

```bash
docker compose -f docker-compose.prod.yml build web
docker compose -f docker-compose.prod.yml -f docker-compose.ssl.yml up -d
docker compose -f docker-compose.prod.yml -f docker-compose.ssl.yml ps -a
```

Для следующих команд этого раздела используем необязательное сокращение в текущем Bash/Zsh-сеансе:

```bash
alias dcssl='docker compose -f docker-compose.prod.yml -f docker-compose.ssl.yml'
```

```bash
dcssl exec web python manage.py createsuperuser
dcssl exec -T nginx nginx -t
dcssl exec -T web python manage.py check --deploy
curl -I http://localhost/
curl -I https://localhost/
curl https://localhost/health/
dcssl logs --tail=100 web celery celery-beat nginx
```

HTTP должен перенаправляться на HTTPS, /health/ возвращает JSON. Nginx слушает 127.0.0.1:80 и 127.0.0.1:443. Если curl не доверяет сертификату, проверьте установку локального CA; `-k` допускается только при диагностике и не подтверждает корректность TLS. При HSTS=0 проверка Django может показывать security.W004; это ожидаемо для локального стенда.

Для перезапуска или остановки:

```bash
dcssl up -d --build
dcssl down
```

### Публичное развёртывание

Текущие конфигурации production-like и local-ssl рассчитаны на localhost, а не на готовый интернет-деплой. Для настоящего домена необходимы DNS, публичные порты/прокси и firewall, действительные сертификаты, корректные server_name и HTTPS-редиректы, ALLOWED_HOSTS и CSRF_TRUSTED_ORIGINS, настоящие SMTP-данные, мониторинг и резервное хранилище.

`docker-compose.acme.yml` предоставляет Certbot и каталоги ACME/Let's Encrypt. `scripts/renew-certificates.sh` запускает renew, проверяет конфигурацию Nginx и делает reload. Прежде чем использовать их на сервере, настройте домен, webroot и монтирование реальных сертификатов в отдельном Nginx/Compose override. Локальная SSL-конфигурация использует mkcert, а не автоматически полученные сертификаты Let's Encrypt. HSTS включайте постепенно после проверки стабильной работы HTTPS и продления сертификатов.

## Тестирование

Изолированный [docker-compose.test.yml](docker-compose.test.yml) использует отдельный project name `abis-test`, образ `abis:test`, PostgreSQL и Redis без опубликованных портов и общих production volumes. Внутренняя сеть не предоставляет внешнего доступа; рабочий .env не передаётся в контейнеры тестов.

Полный прогон:

```bash
docker compose --env-file /dev/null -p abis-test \
    -f docker-compose.test.yml up --build \
    --abort-on-container-exit --exit-code-from tests
```

После прогона остановите только тестовый стек:

```bash
docker compose --env-file /dev/null -p abis-test \
    -f docker-compose.test.yml down
```

При ошибке разрешения имени db в тестовой сети сначала пересоздайте только тестовый стек, затем повторите запуск отдельно:

```bash
docker compose --env-file /dev/null -p abis-test -f docker-compose.test.yml down
docker compose --env-file /dev/null -p abis-test -f docker-compose.test.yml build tests
docker compose --env-file /dev/null -p abis-test -f docker-compose.test.yml up -d --wait db redis
docker compose --env-file /dev/null -p abis-test -f docker-compose.test.yml \
    run --rm tests pytest -x --tb=short -q
```

Для повторной полной регрессии замените параметры pytest на `-ra --strict-markers`. Не изменяйте production URL БД и не отключайте изоляцию ради тестов.

Проверка миграций и Python-зависимостей на локальном HTTPS-стенде:

```bash
dcssl exec -T web python manage.py makemigrations --check --dry-run
dcssl exec -T web python -m pip check
```

Отчёты:

- [Функциональное тестирование](docs/testing/functional-testing.md): 61 успешно пройденный автоматизированный тест в зафиксированном прогоне, ручные и security-проверки.
- [Испытания отказоустойчивости](docs/testing/resilience-testing.md): Redis, Celery, SMTP, зависшие задачи, PostgreSQL, восстановление резервной копии.

Исторические результаты не являются гарантией успешного запуска на новом коммите: после изменений выполняйте тесты повторно.

## Резервное копирование и восстановление

### Создание комплекта

Скрипты запускаются из Bash/Linux и принимают аргументы Docker Compose (например, нужные файлы -f). Перед запуском production-like HTTPS-стек должен работать.

```bash
./scripts/backup-all.sh -f docker-compose.prod.yml -f docker-compose.ssl.yml
```

Скрипт ненадолго останавливает web, worker и beat для согласованного снимка, при необходимости восстанавливает работу сервисов, формирует и проверяет комплект, публикует его под окончательным именем. Планируйте такой запуск в период низкой нагрузки.

Результат в `backups/sets/set_<UTC-timestamp>_<random>/`:

- `*.dump` — PostgreSQL, custom format `pg_dump -Fc`;
- `*.tar.gz` — архив содержимого /app/media;
- `SHA256SUMS` — контрольные суммы обоих файлов.

Для отдельной копии БД или media существуют `scripts/backup-db.sh` и `scripts/backup-media.sh`. Полный комплект предпочтительнее для восстановления.

### Копирование и ротация

```bash
export OFFSITE_DIR=/path/to/verified-backup-storage
export KEEP_BACKUPS=7
./scripts/scheduled-backup.sh -f docker-compose.prod.yml -f docker-compose.ssl.yml
```

OFFSITE_DIR должен указывать на доступное защищённое внешнее хранилище (например, примонтированный отдельный диск или сетевой каталог). Убедитесь, что оно действительно смонтировано, а не является пустым каталогом на системном диске. Скрипт копирует проверенный комплект через rsync во временную директорию, сверяет контрольные суммы, публикует комплект без перезаписи и только затем запускает ротацию **локальных** копий.

```bash
KEEP_BACKUPS=7 ./scripts/rotate-backups.sh
KEEP_BACKUPS=7 ./scripts/rotate-backups.sh --apply
```

Первая команда показывает, что будет удалено, вторая фактически удаляет старые локальные комплекты. KEEP_BACKUPS допускает целое число от 1 до 100; по умолчанию 7. Политику хранения внешних копий нужно настроить отдельно.

Для автоматизации на Linux используйте systemd service Type=oneshot и timer (например, OnCalendar=*-*-* 03:00:00, Persistent=true). Укажите абсолютный WorkingDirectory, пользователя с правами доступа к Docker и хранилищу, OFFSITE_DIR, KEEP_BACKUPS и полный ExecStart с нужными Compose-файлами. Проверьте фактические логи запуска и политику хранения; timer сам по себе не подтверждает создание корректного бэкапа.

### Восстановление на изолированном стенде

Используйте отдельный [docker-compose.restore.yml](docker-compose.restore.yml), **не рабочий стек**. Нужен собранный `abis:production` для сервиса media (см. раздел production-like, сборка web).

Выберите полный комплект. Укажите действительный путь к нему и проверьте его контрольные суммы; при ошибке не продолжайте:

```bash
BACKUP_SET="backups/sets/set_YYYY-MM-DD_HH-MM-SS_XXXXXX"
(cd "$BACKUP_SET" && sha256sum --strict -c SHA256SUMS)
```

Для внешней копии выполните аналогичную проверку в OFFSITE_DIR и сравните манифесты. В комплекте должен быть ровно один dump и один tar.gz.

Запускайте следующие команды в одном терминале Bash; при любой ошибке прекратите восстановление.

```bash
export RESTORE_POSTGRES_PASSWORD="$(openssl rand -hex 24)"
RESTORE_PROJECT="abis-restore-$(date +%Y%m%d%H%M%S)"

restore_compose() {
    docker compose --env-file /dev/null \
        -p "$RESTORE_PROJECT" \
        -f docker-compose.restore.yml --profile restore "$@"
}

START_TIME=$(date +%s)
restore_compose up -d --wait db

restore_compose exec -T db pg_restore \
    -U restore_user -d abis_restore --no-owner --no-privileges --exit-on-error \
    < "$BACKUP_SET"/*.dump

restore_compose run --rm --no-deps -T --user 0 media \
    tar -xzf - -C /app/media < "$BACKUP_SET"/*.tar.gz
```

Проверка восстановленных таблиц и файлов:

```bash
restore_compose exec -T db psql -U restore_user -d abis_restore -c '\dt'
restore_compose exec -T db psql -U restore_user -d abis_restore \
    -c "SELECT COUNT(*) FROM core_feedback; SELECT COUNT(*) FROM core_manufacturer; SELECT COUNT(*) FROM core_heroslider;"
restore_compose exec -T db psql -U restore_user -d abis_restore \
    -c "SELECT logo FROM core_manufacturer;"
restore_compose run --rm --no-deps media find /app/media -type f
```

Сверьте относительные пути из полей FileField/ImageField (логотипы производителей, изображения клиентов, групп, слайдов и настроек) с файлами внутри /app/media. Зафиксируйте число записей и время:

```bash
echo "Recovery time: $(($(date +%s) - START_TIME)) seconds"
```

После проверки при необходимости удалите **только временный** проект и его volumes, предварительно убедившись, что RESTORE_PROJECT задан и соответствует созданному стенду:

```bash
restore_compose ps -a
restore_compose down -v
unset RESTORE_POSTGRES_PASSWORD
```

Не используйте restore-команды или down -v для production-проекта. Восстановление в реальную production БД требует отдельного плана, резервной копии текущих данных и согласованного окна обслуживания.

## Структура проекта

```text
abis/
├── apps/
│   └── core/
│       ├── admin.py             # Управление контентом и заявками
│       ├── models.py            # Модели PostgreSQL
│       ├── forms.py             # Валидация обращений
│       ├── views.py             # HTTP-представления
│       ├── urls.py              # Маршруты приложения
│       ├── tasks.py             # Celery, retry, recovery
│       ├── migrations/          # Миграции БД
│       ├── templates/           # Шаблоны и HTML-фрагменты
│       └── tests/               # Автоматизированные тесты
├── config/
│   ├── settings.py              # Настройки Django / инфраструктуры
│   ├── urls.py
│   ├── celery.py
│   └── wsgi.py
├── static/src/                  # JS, SCSS и исходные ресурсы
├── nginx/                       # HTTP и локальная SSL-конфигурации
├── scripts/                     # Backup, ротация, renewal
├── docs/testing/                # Отчёты проверок
├── Dockerfile                   # Образ разработки
├── Dockerfile.prod              # Production-like multi-stage образ
├── docker-compose.yml           # Разработка
├── docker-compose.prod.yml      # Production-like HTTP
├── docker-compose.ssl.yml       # Локальный HTTPS overlay
├── docker-compose.acme.yml      # Certbot / ACME overlay
├── docker-compose.test.yml      # Изолированные тесты
├── docker-compose.restore.yml   # Изолированное восстановление
├── .env.example
├── .env.restore.example
├── manage.py
├── pyproject.toml
├── poetry.lock
├── package.json
├── package-lock.json
├── vite.config.js
└── pytest.ini
```

Файл .env и каталоги static/dist, staticfiles, media, backups и nginx/certs создаются локально или внутри контейнеров и не должны попадать в историю Git. Пользовательские файлы и БД сохраняются в Docker volumes; собранные frontend-ресурсы генерируются при сборке.

## Диагностика

- Если сайт не запускается, начните с `docker compose -f <нужный-файл> ps -a` и logs для web, migrate, db и nginx; для HTTPS указывайте оба Compose-файла. Проверьте реальный .env локально, не публикуя его.
- При отсутствии статики проверьте сборку Vite и collectstatic; при пустых блоках контента наполните БД через Django Admin.
- Если заявка остаётся pending, проверьте состояние Redis, celery, celery-beat, настройки SMTP и next_retry_at.
- Если /health/ отвечает, а главная страница недоступна, проверяйте зависимости (в частности PostgreSQL); liveness не заменяет readiness.
- При проблемах с сертификатом проверьте наличие файлов в nginx/certs, доверие локальному CA и nginx -t.
