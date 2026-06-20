## Быстрый старт

### Вариант 1: Локально (Go 1.21+)

```bash
git clone <repo\>
cd message-broker
chmod +x run.sh scripts/demo.sh
./run.sh        # запускает QM + Broker в фоне

# В другом терминале:
./bin/publisher -count=100 -topic=events
./bin/subscriber -group=group-a -topic=events
```

### Вариант 2: Docker Compose

```bash
docker-compose up -d queue-manager broker

# Запустить демо (publisher + 2 subscribers)
docker-compose --profile demo up
```

### Вариант 3: Два хоста / разные порты

На хосте A (или порту 8080/8081):
```bash
QM_PORT=8080 ./bin/qm
BROKER_PORT=8081 ./bin/broker
```

На хосте B — подписчик, указывающий на хост A:
```bash
./bin/subscriber -broker=http://hostA:8081 -qm=http://hostA:8080 -group=remote-group -topic=events
```

---

## API Reference

### Broker (port 8081)

#### `POST /publish?topic=<name>`
Записать сообщение в топик.
```json
// Body
{"payload": "your message here"}
// Response
{"status":"ok","id":42,"topic":"events"}
```

#### `GET /fetch?topic=<name>&offset=<n>&limit=<n>`
Получить порцию сообщений начиная с offset.
```json
{"messages":[{"id":0,"topic":"events","payload":"...","timestamp":1234567890}],"count":1}
```

#### `GET /status`
Количество сообщений по каждому топику.

---

### Queue Manager (port 8080)

#### `POST /reserve`
Зарезервировать диапазон offset для группы (атомарно).
```json
// Body
{"topic":"events","group_id":"group-a","count":10}
// Response
{"topic":"events","group_id":"group-a","from_offset":0,"count":10}
```

#### `POST /return-unused`
Вернуть незаполненный конец диапазона (если брокер вернул меньше сообщений).
```json
{"topic":"events","group_id":"group-a","unused_offset":7}
```

#### `GET /offset?topic=<name>&group_id=<id>`
Текущий offset группы.

#### `POST /ack`
Подтвердить обработку сообщения (сдвигает offset, если не был зарезервирован).
```json
{"topic":"events","group_id":"group-a","offset":5}
```

#### `GET /status`
Все группы, их offsets и список брокеров.

---

## Тест-сценарии

Запустите автоматический прогон всех 4 сценариев:
```bash
bash scripts/demo.sh
```

### 1. Data Safety — 1000 сообщений переживают kill -9

```bash
./bin/publisher -count=1000 -topic=events
kill -9 $(pgrep -f "./bin/broker")
./bin/broker &           # перезапуск
./bin/subscriber -group=test -topic=events   # читает все 1000
```

**Почему работает:** брокер пишет каждое сообщение в `.jsonl` через `O_APPEND` и `fsync`-совместимый режим. При перезапуске файл читается целиком с нуля.

### 2. Load Balancing — 2 подписчика в одной группе делят сообщения

```bash
./bin/publisher -count=10 -topic=events &
./bin/subscriber -group=group-a -topic=events &   # получит ~5
./bin/subscriber -group=group-a -topic=events &   # получит ~5
```

**Почему работает:** каждый вызов `POST /reserve` атомарно забирает следующий диапазон. Два подписчика никогда не получат пересекающиеся диапазоны.

### 3. Restart from Offset — подписчик продолжает с места остановки

```bash
./bin/subscriber -group=group-a &   # читает первые сообщения
# ... останавливаем процесс
./bin/publisher -count=20 &         # новые сообщения
./bin/subscriber -group=group-a &   # стартует с сохранённого offset
```

**Почему работает:** МО сохраняет offset в `data/offsets.json` после каждой резервации. После перезапуска подписчик получает актуальный offset.

### 4. Multiple Groups — разные группы читают одно и то же независимо

```bash
./bin/subscriber -group=group-a -topic=events &
./bin/subscriber -group=group-b -topic=events &
./bin/publisher -count=5 -topic=events
# Обе группы прочитают все 5 сообщений
```

**Почему работает:** каждая группа имеет свой независимый offset в МО. Брокер всегда выдаёт сообщения по абсолютному offset, не удаляя их.

---
