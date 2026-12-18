# Практика № 6. Prometheus, Grafana и Mattermost

Стек собирает метрики Prometheus, Linux-хоста Docker, контейнеров и PostgreSQL из практики № 2. Для Docker Desktop метрики node_exporter относятся к Linux-среде Docker. Сервисы экспортёров доступны внутри Docker-сети. Интерфейсы Grafana и Prometheus доступны только на локальных портах 3000 и 9090.

Перед запуском нужны работающая база `app-db` в сети `practice6_app_net` и Mattermost в сети `practice4_mattermost`. Для чтения статистики PostgreSQL используется пользователь `exporter` с ролью `pg_read_all_stats`. Исходный workflow ветки `monitoring` получает из секретов `PG_EXPORTER_PASSWORD`, `GRAFANA_PASSWORD` и `MATTERMOST_WEBHOOK_URL`.

Перед деплоем проверяются Compose, конфигурация Prometheus и правила. После запуска скрипт подтверждает четыре цели, здоровье Grafana, три дашборда и получение метрик контейнеров из обеих практик. Для Docker используется дашборд [193](https://grafana.com/grafana/dashboards/193-docker-monitoring/). Ссылка 11003 в задании ведёт на дашборд Metasploit. Версия cAdvisor 0.60.6 поддерживает используемое в Docker Desktop хранилище overlayfs.

При остановке PostgreSQL сам процесс экспортёра может продолжать отвечать на HTTP. Для контроля состояния базы используется метрика `pg_up`, а для доступности экспортёра используется `up`. Grafana отправляет уведомления в Mattermost через Slack-совместимый входящий вебхук. Скрипт `verify-alert.ps1` отправляет тестовое уведомление и измеряет доставку сообщений об отказе и о восстановлении. Он останавливает только учебный контейнер `app-db` и запускает его обратно даже при ошибке проверки.

## Запуск на учебном стенде

1. Запустите [приложение из практики № 2](https://github.com/MukhammadGazikov/devops-practice-2) командой `docker compose -p practice6 up -d --build --wait`. У Compose-проекта появится сеть `practice6_app_net`.
2. Запустите [Mattermost из практики № 4](https://github.com/MukhammadGazikov/mattermost-migration-practice). Он подключится к сети `practice4_mattermost`.
3. Создайте роль `exporter` в базе приложения, выдайте ей роль `pg_read_all_stats` и задайте пароль в `PG_EXPORTER_PASSWORD`. Задайте `GRAFANA_PASSWORD` и `MM_ADMIN_PASSWORD`. В PowerShell выполните `$env:MATTERMOST_WEBHOOK_URL = ./setup-webhook.ps1`.
4. Выполните `./deploy.ps1` и откройте `http://127.0.0.1:3000/` и `http://127.0.0.1:9090/`. Для проверки доставки уведомлений на этом учебном стенде запустите `./verify-alert.ps1`.

Публичный GitHub Actions проверяет Compose и правила Prometheus на runner GitHub. Шаблон [workflows/monitoring.yml](workflows/monitoring.yml) показывает развёртывание из приватного репозитория на стенде с внешними Docker-сетями.
