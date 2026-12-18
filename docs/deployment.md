# Развёртывание ABIS на VPS

Статус: план этапа 17. На 18.12.2026 приложение проверено на локальном production-like стенде, но данный сценарий публичного развёртывания ещё не выполнялся. Команды ниже предназначены для будущего выполнения после выбора VPS, домена и окна обслуживания. Не переносить локальные настройки и секреты без проверки.

## 1. Подготовка VPS

Пример целевой среды: Ubuntu Server 24.04 LTS, 2 vCPU, 4 ГБ RAM и от 40 ГБ SSD. Это стартовая оценка, не результат нагрузочного тестирования; учитывать размер media, PostgreSQL, сборок, журналов и нескольких резервных комплектов. Уточнить требования у владельца сайта, доступность SMTP, DNS и резервного хранилища.

- Получить доступ SSH по ключу; создать отдельного пользователя для эксплуатации (в примерах ниже abisdeploy), с sudo по необходимости. Проверить вход по ключу в отдельной сессии перед отключением парольного входа и входа root по SSH.
- Обновить систему, проверить время, свободное место и наличие автоматических security-обновлений. Планировать перезагрузки.
- На firewall провайдера разрешить SSH (желательно только с доверенных адресов), HTTP 80 и HTTPS 443. Не публиковать 5432, 6379, 8000, 5173 или Docker API. Docker может обходить правила UFW для опубликованных портов: проверить firewall провайдера и правила Docker, а не полагаться только на UFW.
- Определить требования к хранению персональных данных, срокам хранения заявок и бэкапов; ограничить доступ к журналам, media и БД. Назначить ответственного за DNS, сертификаты, обновления и восстановление.
- Создать рабочий каталог /srv/abis и отдельное внешнее хранилище (например, отдельный примонтированный диск/сетевой ресурс /mnt/abis-offsite, предпочтительно вне VPS). Снимок всего VPS у провайдера может дополнить, но не заменить проверенные резервные копии.

Пример подготовки Ubuntu (выполнять под уполномоченным пользователем):

~~~bash
sudo apt update
sudo apt upgrade
sudo apt install ca-certificates curl git rsync util-linux coreutils findutils tar gzip openssl dnsutils
sudo install -d -m 0750 -o abisdeploy -g abisdeploy /srv/abis
timedatectl status
df -h
free -h
~~~

Установить согласованный часовой пояс хоста и записать его; время запуска systemd timer зависит от него, а имена резервных комплектов используют UTC.

## 2. Установка Docker

Установить Docker Engine из официального apt-репозитория Docker для выбранной версии Ubuntu: [инструкция](https://docs.docker.com/engine/install/ubuntu/). Не использовать convenience script для production, проверить актуальность инструкции при развёртывании. После подключения официального репозитория:

~~~bash
sudo apt update
sudo apt install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker
sudo docker run --rm hello-world
docker --version
docker compose version
~~~

Для предложенных Compose overrides необходима поддержка !override (Compose 2.24.4 или новее). Документация: [Compose merge](https://docs.docker.com/reference/compose-file/merge/).

Предусмотреть возможность запуска Docker от abisdeploy для обновления и systemd-backup. При использовании обычного Docker Engine:

~~~bash
sudo usermod -aG docker abisdeploy
~~~

После повторного входа проверить docker info. Членство в группе docker практически эквивалентно root-доступу; не предоставлять его посторонним пользователям. Python, Node.js, Poetry, PostgreSQL и Redis устанавливать на VPS отдельно не требуется.

Клонирование под abisdeploy:

~~~bash
git clone https://github.com/MaxHazip/abis.git /srv/abis
cd /srv/abis
git fetch origin
git switch --detach <approved-commit-or-tag>
git rev-parse HEAD
git status --short
~~~

Заменить значение в угловых скобках проверенным SHA или тегом релиза; если репозиторий закрыт, использовать отдельный read-only deploy key/утверждённый способ доступа. Не передавать токены в URL. Всегда использовать стабильное имя Compose-проекта abis, чтобы не получить случайно новую пустую БД. Не запускать dev-стек на том же хосте.

## 3. DNS и обязательная адаптация конфигурации (этап 17)

В примерах example.com — условный домен, а 203.0.113.10 — адрес исключительно для документации. Заменить их на фактические значения.

| Запись | Значение |
|---|---|
| A @ | Публичный IPv4 VPS |
| A www или CNAME www | Тот же IPv4 или основной домен, только если нужен www |
| AAAA | Реальный доступный IPv6, только если IPv6 полностью настроен |

~~~bash
dig +short A example.com
dig +short AAAA example.com
dig +short A www.example.com
~~~

Проверить распространение DNS с внешней сети. Не оставлять устаревшие AAAA, указывающие на другой сервер. Если используется CDN/proxy, проверить возможность ACME HTTP-01 и корректное определение IP клиента для ограничения запросов; предложенный сценарий рассчитан на прямой доступ к Nginx.

### Что нужно изменить именно на этапе 17

Текущий docker-compose.prod.yml публикует 127.0.0.1:80; docker-compose.ssl.yml добавляет 127.0.0.1:443 и локальный сертификат. nginx/default.conf и nginx/local-ssl.conf используют localhost; последний содержит редирект на localhost и сертификаты mkcert. Локальный systemd-сервис использует пользователя superuser и путь /home/superuser/Рабочий стол/abis. На VPS это не подходит.

Не менять проверенную локальную конфигурацию. Подготовить отдельные файлы (пока это предлагаемые имена, в репозитории их нет):

- docker-compose.vps-http.yml + nginx/vps-http.conf для получения первого сертификата;
- docker-compose.vps.yml + nginx/vps-ssl.conf для публичной эксплуатации;
- systemd units с реальным путём и пользователем VPS.

HTTP override, только для bootstrap:

~~~yaml
services:
  nginx:
    ports: !override
      - "80:80"
    volumes:
      - ./nginx/vps-http.conf:/etc/nginx/conf.d/default.conf:ro
      - ./nginx/acme-webroot:/var/www/certbot:ro
~~~

HTTP Nginx до выпуска сертификата (не публиковать приложение и админку через незашифрованный HTTP):

~~~nginx
server {
    listen 80;
    server_name example.com;

    location ^~ /.well-known/acme-challenge/ {
        root /var/www/certbot;
        try_files $uri =404;
    }

    location / {
        return 404;
    }
}
~~~

Финальный override:

~~~yaml
services:
  nginx:
    ports: !override
      - "80:80"
      - "443:443"
    volumes:
      - ./nginx/vps-ssl.conf:/etc/nginx/conf.d/default.conf:ro
      - ./nginx/acme-webroot:/var/www/certbot:ro
      - ./nginx/letsencrypt:/etc/letsencrypt:ro
~~~

!override заменяет список ports целиком: обычное добавление 80:80 может сохранить loopback mapping и привести к конфликту. Прежние static/media mounts сохраняются при слиянии по target. При наличии IPv6 проверить публикацию и Nginx listen [::]:80/443 на выбранном хосте.

Создать nginx/vps-ssl.conf на основе nginx/local-ssl.conf. В обоих server установить реальные имена. В HTTP-блоке сохранить ACME location, остальные запросы переводить на https://example.com$request_uri (канонический домен, без редиректа на localhost). В HTTPS-блоке использовать:

~~~nginx
ssl_certificate /etc/letsencrypt/live/example.com/fullchain.pem;
ssl_certificate_key /etc/letsencrypt/live/example.com/privkey.pem;
ssl_protocols TLSv1.2 TLSv1.3;
~~~

Сохранить существующие upstream web:8000, выдачу static/media, client_max_body_size, rate limits формы и POST авторизации, proxy_set_header Host и X-Forwarded-Proto $scheme во всех proxy locations. Не доверять X-Forwarded-Proto из входящего запроса. Gunicorn доступен только через внутреннюю сеть. Не подключать docker-compose.ssl.yml (локальный mkcert) на VPS.

## 4. Конфигурация .env

Из корня проекта под abisdeploy:

~~~bash
umask 077
cp .env.example .env
chmod 600 .env
openssl rand -hex 32
openssl rand -hex 32
~~~

Заменить все шаблонные значения, используя два разных секрета:

~~~dotenv
SECRET_KEY=<random-django-secret>
DEBUG=False
ALLOWED_HOSTS=example.com,localhost
POSTGRES_DB=abis
POSTGRES_USER=abis
POSTGRES_PASSWORD=<random-db-password>
POSTGRES_URL=postgres://abis:<random-db-password>@db:5432/abis
REDIS_URL=redis://redis:6379/1
CELERY_BROKER_URL=redis://redis:6379/0
EMAIL_HOST=<smtp-host>
EMAIL_PORT=465
EMAIL_USE_SSL=True
EMAIL_USE_TLS=False
EMAIL_HOST_USER=<smtp-login>
EMAIL_HOST_PASSWORD=<smtp-app-password>
DEFAULT_FROM_EMAIL=<sender-address>
EMAIL_TIMEOUT=20
CSRF_TRUSTED_ORIGINS=https://example.com
SESSION_COOKIE_SECURE=True
CSRF_COOKIE_SECURE=True
SECURE_SSL_REDIRECT=True
SECURE_HSTS_SECONDS=0
SECURE_HSTS_INCLUDE_SUBDOMAINS=False
SECURE_HSTS_PRELOAD=False
~~~

Добавить www.example.com в ALLOWED_HOSTS и https://www.example.com в CSRF_TRUSTED_ORIGINS, если используется www и сертификат включает это имя. localhost обязателен для текущего внутреннего healthcheck web. HTTPS-cookie и SSL redirect включены с начала: bootstrap Nginx не проксирует HTTP, а /health/ исключён из редиректа Django.

SMTP: порт и SSL/TLS согласовать с провайдером, например 587 с TLS (SSL=False); не включать оба режима одновременно. Пароль PostgreSQL в URL должен соответствовать POSTGRES_PASSWORD; при специальных символах URL-кодировать. Не менять пароль существующего DB volume только через .env. Секреты, ключи сертификатов и .env хранить вне Git, не выводить полный docker compose config в публичные логи. Проверить .gitignore и .dockerignore перед сборкой.

## 5. Запуск сервисов и миграций

В одном Bash-сеансе определить функции (использовать их из /srv/abis; в systemd указывать полные команды, не alias):

~~~bash
dc_http() {
    docker compose -p abis -f docker-compose.prod.yml -f docker-compose.vps-http.yml -f docker-compose.acme.yml "$@"
}
dc() {
    docker compose -p abis -f docker-compose.prod.yml -f docker-compose.vps.yml -f docker-compose.acme.yml "$@"
}
mkdir -p nginx/acme-webroot nginx/letsencrypt nginx/certbot-work
dc_http config -q
dc_http build web
dc_http up -d
dc_http ps -a
dc_http logs --tail=100 migrate
dc_http exec -T nginx nginx -t
~~~

Сервис migrate использует общий abis:production, выполняет manage.py migrate --noinput. Web, worker, beat зависят от успешного завершения migrate; db и redis имеют healthchecks. Ожидаем Exited (0) для migrate, healthy для db/redis/web, running для nginx/worker/beat. При ошибке миграций остановиться, выяснить причину, не запускать приложение без успешного migrate.

~~~bash
dc_http exec -T web python manage.py showmigrations
dc_http exec -T web python manage.py makemigrations --check --dry-run
dc_http exec -T web python -m pip check
~~~

Не переносить production-секреты в тестовый проект. Если требуется повторная регрессия, использовать изолированный docker-compose.test.yml (см. [README](../README.md)).

## 6. Получение и продление TLS-сертификата

Сначала проверить, что путь ACME доступен с внешней сети по HTTP:

~~~bash
mkdir -p nginx/acme-webroot/.well-known/acme-challenge
printf 'abis-acme-test\n' > nginx/acme-webroot/.well-known/acme-challenge/test-token
curl -f http://example.com/.well-known/acme-challenge/test-token
rm nginx/acme-webroot/.well-known/acme-challenge/test-token
~~~

Провести запрос и с другой машины. Если DNS или HTTP недоступны, не выполнять выпуск до исправления. Сервис certbot находится в docker-compose.acme.yml; его тома bind mount совпадают с путями, доступными Nginx. Официальное руководство: [Certbot](https://eff-certbot.readthedocs.io/en/stable/using.html).

~~~bash
dc_http run --rm --no-deps certbot certonly --webroot \
    -w /var/www/certbot -d example.com \
    --email <real-admin-email> --agree-tos --non-interactive --dry-run
~~~

После успешного dry run повторить ту же команду без --dry-run. Если нужен www, добавить -d www.example.com в оба вызова. Не выполнять многократные принудительные выпуски. Проверить сертификат и фактический путь lineage (имя может отличаться):

~~~bash
dc_http run --rm --no-deps certbot certificates
~~~

Подготовить финальный Nginx с фактическими путями сертификата. Не запускать SSL-блок до получения файлов. Переключить только Nginx:

~~~bash
dc config -q
dc run --rm --no-deps nginx nginx -t
dc up -d --no-deps --force-recreate nginx
dc exec -T nginx nginx -t
curl -I http://example.com/
curl -I https://example.com/
curl -fsS https://example.com/health/
dc ps -a
dc exec -T web python manage.py check --deploy
~~~

Ожидается HTTP 301 на HTTPS, HTTPS 200 без -k, health JSON {"status":"ok"}. Health endpoint проверяет liveness, а не PostgreSQL/Redis/SMTP. Проверить также страницу, статику, media, заголовки безопасности, Secure/HttpOnly/SameSite cookie, rate limit и отсутствие публичных внутренних портов. На новый домен не переносить доверие mkcert.

### Продление и HSTS

~~~bash
dc run --rm --no-deps certbot renew --webroot -w /var/www/certbot --dry-run
bash scripts/renew-certificates.sh -p abis -f docker-compose.prod.yml -f docker-compose.vps.yml -f docker-compose.acme.yml
~~~

Скрипт renew-certificates.sh уже вызывает renew, проверяет Nginx и делает reload. Настроить отдельный systemd oneshot/timer (например, дважды в сутки, Persistent=true, RandomizedDelaySec) с тем же WorkingDirectory, пользователем, аргументами Compose, что и backup. Не запускать конкурирующие продления. Проверить journalctl и дату истечения TLS, настроить оповещение.

HSTS включить только после успешных HTTPS и renew dry run: установить SECURE_HSTS_SECONDS=60, пересоздать web (dc up -d --no-deps --force-recreate web), проверить Strict-Transport-Security через curl и check --deploy. При стабильной работе повышать 3600, 86400, 604800, 31536000. Не включать includeSubDomains или preload без отдельной оценки всех поддоменов. При ошибке TLS ранее сохранённая политика HSTS не отменяется сразу только изменением .env. До включения ожидается security.W004.

После пересоздания web проверить доступность сайта через Nginx; при смене IP upstream, если Nginx не разрешил его заново, проверить конфиг и reload/recreate Nginx.

## 7. Создание администратора и приёмка

Только после проверенного HTTPS:

~~~bash
dc exec web python manage.py createsuperuser
~~~

Создать уникальные учётные данные, сохранить пароль в менеджере паролей. Не указывать пароль в командной строке, репозитории или .env. Зайти в https://example.com/admin/. Наполнить контент (контакты, настройки сайта, товарные группы, производители, клиенты, слайды). Если переносится существующий сайт, сначала согласовать перенос данных и выполнить восстановление в изолированной среде.

В Contacts.email установить контролируемый адрес получателя до теста формы; DEFAULT_FROM_EMAIL — отправитель и резервный получатель. Проверить отправку заявки и письма на тестовый адрес, валидацию, согласие, админку, статусы Celery и повторные попытки. Удалить тестовые записи по согласованной процедуре. Просмотреть логи без публикации персональных данных.

## 8. Резервное копирование

Использовать существующие scripts/backup-all.sh, scheduled-backup.sh, rotate-backups.sh. Комплект состоит из dump, tar.gz и SHA256SUMS. Скрипт временно останавливает web, celery, celery-beat и затем восстанавливает их; выбрать окно низкой нагрузки. Внешний комплект публикуется только после сверки, затем ротируются локальные копии.

Внешний ресурс должен быть смонтирован, защищён от неавторизованного доступа и иметь достаточное место. Создать каталог с доступом abisdeploy, права 0700; не считать другой каталог того же диска полноценной offsite-копией. Отдельно установить политику хранения, шифрование и мониторинг внешних копий. Секреты .env, TLS/ACME state и VPS-конфигурация не входят в комплект DB/media — сохранить их отдельно зашифрованными, с проверкой восстановления и доступа.

~~~bash
mountpoint -q /mnt/abis-offsite
OFFSITE_DIR=/mnt/abis-offsite/sets KEEP_BACKUPS=7 \
    ./scripts/scheduled-backup.sh -p abis -f docker-compose.prod.yml \
    -f docker-compose.vps.yml -f docker-compose.acme.yml
~~~

Не продолжать при ошибке mountpoint. Проверить SHA256SUMS локального и внешнего комплекта из соответствующих директорий, количество комплектов, логи и восстановление на отдельном проекте через docker-compose.restore.yml (пошаговые команды в [README](../README.md#восстановление-на-изолированном-стенде)). Зафиксировать RPO/RTO; при дневном интервале возможна потеря данных с последнего успешного снимка, а не гарантированные 24 часа при сбоях.

### Systemd на VPS

Следующий шаблон /etc/systemd/system/abis-backup.service заменяет локальные WorkingDirectory и User. Сначала проверить реальное имя пользователя и абсолютный путь, корректность монтирования и доступ к Docker.

~~~ini
[Unit]
Description=ABIS scheduled backup
Requires=docker.service
After=docker.service
RequiresMountsFor=/mnt/abis-offsite

[Service]
Type=oneshot
User=abisdeploy
WorkingDirectory=/srv/abis
UMask=0077
Environment=OFFSITE_DIR=/mnt/abis-offsite/sets
Environment=KEEP_BACKUPS=7
ExecStartPre=/usr/bin/mountpoint -q /mnt/abis-offsite
ExecStart=/usr/bin/bash scripts/scheduled-backup.sh -p abis -f docker-compose.prod.yml -f docker-compose.vps.yml -f docker-compose.acme.yml
~~~

/etc/systemd/system/abis-backup.timer:

~~~ini
[Unit]
Description=Daily ABIS backup

[Timer]
OnCalendar=*-*-* 03:00:00
Persistent=true
Unit=abis-backup.service

[Install]
WantedBy=timers.target
~~~

~~~bash
sudo systemd-analyze verify /etc/systemd/system/abis-backup.service /etc/systemd/system/abis-backup.timer
sudo systemctl daemon-reload
sudo systemctl start abis-backup.service
sudo journalctl -u abis-backup.service -n 50 --no-pager
sudo systemctl enable --now abis-backup.timer
systemctl list-timers abis-backup.timer
~~~

Включать таймер только после успешного ручного запуска. Настроить оповещение при неуспешном backup, отсутствии свежей внешней копии, заполнении диска и приближении срока истечения сертификата. Регулярно проводить контрольное восстановление.

## 9. Обновление приложения

Обновления выполнять из проверенного SHA/тега, не через неопределённый git pull в production. Запланировать окно обслуживания, отключить публичный доступ к записи (maintenance на уровне Nginx/провайдера, не останавливая Nginx до проверки backup), исключить параллельный запуск backup/renew/deploy. Остановить таймеры и дождаться завершения уже запущенных сервисов. Сохранить текущую конфигурацию и исходный SHA. Убедиться, что локальные VPS-файлы не будут перезаписаны при переключении ревизии.

~~~bash
cd /srv/abis
git status --short
git rev-parse HEAD
dc ps -a
sudo systemctl stop abis-backup.timer
# дождаться завершения активного abis-backup.service; аналогично timer продления
OLD_SHA="$(git rev-parse HEAD)"
docker image tag abis:production "abis:rollback-$OLD_SHA"
BACKUP_SET="$(./scripts/backup-all.sh -p abis -f docker-compose.prod.yml -f docker-compose.vps.yml -f docker-compose.acme.yml)"
(cd "$BACKUP_SET" && sha256sum --strict -c SHA256SUMS)
~~~

Перед изменением данных проверить наличие независимой внешней копии именно этого комплекта (скопировать и сверить без перезаписи). До завершения обновления оставить трафик записи закрытым: backup сам перезапускает сервисы. Зафиксировать OLD_SHA, тег образа и путь к комплекту вне терминальной сессии.

~~~bash
dc stop web celery celery-beat
git fetch origin
git switch --detach <new-tested-commit-or-tag>
dc config -q
dc build web
~~~

Проверить миграции нового релиза, совместимость с текущей схемой, обратимость и инструкции автора изменений. Для проверки плана используется новый образ без запуска приложения:

~~~bash
dc run --rm --no-deps migrate python manage.py migrate --plan
~~~

Затем принудительно пересоздать одноразовый migrate без запуска приложения; проверить код завершения:

~~~bash
dc up --no-deps --force-recreate --exit-code-from migrate migrate
~~~

При ненулевом коде не продолжать. После удачной миграции:

~~~bash
dc up -d --force-recreate web celery celery-beat
dc up -d --no-deps --force-recreate nginx
dc ps -a
dc exec -T nginx nginx -t
dc exec -T web python manage.py makemigrations --check --dry-run
dc exec -T web python manage.py check --deploy
dc exec -T web python -m pip check
curl -I https://example.com/
curl -fsS https://example.com/health/
~~~

Compose может повторно запустить идемпотентный migrate, проверять Exited (0) и готовность web. Повторить smoke-тесты формы, админки, статических файлов и фоновых задач (включая SMTP). Проверить содержимое БД и media. Открыть доступ только после приёмки, включить backup/renew timers и убедиться, что они активны. Записать SHA релиза, версии образов, время, результаты и резервный комплект. Не удалять старый образ/версию или копию сразу; не выполнять docker system prune -a и down -v без анализа.

## 10. Откат (rollback)

Если новая версия не проходит приёмку, оставить публичную запись закрытой, остановить web, celery, celery-beat, не удалять volumes. Сохранить логи и текущие данные. Выбор процедуры зависит от миграций.

### 10.1. Откат кода при совместимой схеме БД

Применять только если предыдущий код совместим с текущей БД, media и состоянием задач. Проверить существование OLD_SHA, образа и совместимость конфигурации. Для точного отката использовать сохранённый образ, а не пересборку старого кода с потенциально изменившимися базовыми образами.

~~~bash
dc stop web celery celery-beat
git switch --detach "$OLD_SHA"
docker image tag "abis:rollback-$OLD_SHA" abis:production
dc config -q
dc up -d --no-deps --no-build --pull never --force-recreate web celery celery-beat
dc up -d --no-deps --force-recreate nginx
dc ps -a
dc exec -T web python manage.py showmigrations
curl -fsS https://example.com/health/
~~~

--no-deps здесь намеренно не повторяет миграции при откате; предварительно убедиться, что db/redis healthy и схема совместима. Если нужно восстановить VPS-конфигурацию, делать это из сохранённой версии, не заменяя актуальные сертификаты старыми без необходимости. Проверить весь smoke-набор перед открытием трафика и возобновлением таймеров.

### 10.2. Откат при несовместимых или необратимых миграциях

Простая замена кода не возвращает схему/содержимое БД. Если миграция обратима, её обратный план должен быть проверен заранее на копии данных; выполнять только утверждённую процедуру. Иначе:

1. Сохранить текущее состояние БД, media и логов отдельно, даже если обновление неудачно. Не перезапускать сломанную систему только ради backup-all.sh; для остановленного приложения нужен отдельный согласованный экспорт.
2. Проверить SHA-256 предрелизного комплекта и полноту; восстановить на отдельном Compose-проекте (docker-compose.restore.yml), сверить записи и media-файлы.
3. Согласовать с владельцем возможную потерю изменений и заявок после снимка; при необходимости подготовить перенос этих записей и учёт уже отправленных писем (возможны дубли).
4. Восстановить БД и media в новые выделенные volumes/окружение со старой совместимой версией приложения и конфигурации. Не накатывать дамп поверх рабочей БД и не очищать существующие volumes. Переключение на восстановленные volumes, их владельцы/права (app UID/GID 10001 для media), безопасное состояние Redis/очередей, статика и Beat требуют отдельного подтверждённого плана. Сохранить исходные volumes до приёмки.
5. Проверить приложение, миграции, статус заявок, media, отсутствие нежелательной отправки SMTP, TLS и Nginx. Зафиксировать достигнутые RPO/RTO. После подтверждения открыть трафик и включить таймеры.

В репозитории имеется средство изолированной проверки восстановления, но автоматический production rollback DB/media пока не реализован. Точное переключение production volumes и проверку восстановления с реальными данными выполнить на этапе 17 в согласованное окно, не экспериментировать на единственной копии.

## Контрольный список этапа 17

- [ ] VPS подготовлен, SSH и firewall проверены, Docker установлен.
- [ ] DNS соответствует VPS; домен и SMTP согласованы.
- [ ] VPS overrides и Nginx адаптированы, localhost/mkcert не используются для публичного TLS; наружу опубликованы только 80/443.
- [ ] Секреты, volumes и права проверены; миграции успешны; сервисы healthy/running.
- [ ] TLS выпущен; curl без -k; renew dry run успешен; таймер продления проверен.
- [ ] HSTS включён постепенно, check --deploy проверен, оставшиеся замечания задокументированы.
- [ ] Администратор создан, контент и контактный получатель настроены; smoke-тесты и SMTP пройдены.
- [ ] Backup systemd использует реальные User/WorkingDirectory/OFFSITE_DIR; внешнее хранилище и восстановление проверены.
- [ ] Зафиксированы рабочий релиз, проверенный план обновления и отката, ответственные и мониторинг.

Связанные документы: [README](../README.md), [функциональное тестирование](testing/functional-testing.md), [отказоустойчивость](testing/resilience-testing.md). Все публичные проверки и адаптацию предстоит выполнить на VPS; исторические локальные PASS не означают завершение этапа 17.
