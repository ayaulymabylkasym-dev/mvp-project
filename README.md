# Smart Tourism: Nginx HTTPS және web масштабтау (Лаб 12)



## Архитектура

Браузер → HTTPS Nginx → web / web_replica → PostgreSQL primary ⇒ standby

| Сервис | Міндеті | Сыртқы порт |
|---|---|---|
| nginx | TLS, reverse proxy, static, жүктеме бөлу | 80, 443 |
| web, web_replica | Қосымшаның екі бірдей данасы | жоқ (expose 5000) |
| postgres_primary | Барлық жазу операциялары | жоқ |
| postgres_standby | Реплика, тек оқу | жоқ |

## 1. Талаптар

Docker Desktop (немесе Docker Engine + Compose), Git, OpenSSL.

## 2. `.env` файлын жасау


```
SECRET_KEY=ұзын_кездейсоқ_жол
GITHUB_URL=https://github.com/<user>/<repo>
ADMIN_EMAIL=admin@example.com
ADMIN_PASSWORD=күшті_пароль
```

## 3. Сертификат жасау



```bash
mkdir -p nginx/certs
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout nginx/certs/lab.local.key \
  -out nginx/certs/lab.local.crt \
  -subj "/CN=lab.local" \
  -addext "subjectAltName=DNS:lab.local"

openssl x509 -in nginx/certs/lab.local.crt -noout -subject -dates -ext subjectAltName
```

SAN өрісінде `DNS:lab.local` көрінуі керек.

## 4. hosts жазбасы

Windows (PowerShell, **Administrator**):

```powershell
Add-Content C:\Windows\System32\drivers\etc\hosts "127.0.0.1  lab.local"
```


## 5. Іске қосу

```bash
docker compose config
docker compose up -d --build
docker compose ps
docker compose exec nginx nginx -t
```


## 6. Тексеру

```bash
curl -I http://lab.local              # 301 -> https://lab.local/
curl -k https://lab.local/nginx-health # nginx ok
curl -kI https://lab.local/static/style.css  # 200, Server: nginx, Cache-Control
for i in 1 2 3 4 5 6; do curl -sk https://lab.local/health; echo; done
```

`/health` жауабындағы `instance` екі түрлі болуы керек.
Браузерде: https://lab.local (self-signed сертификат ескертуі: Advanced → Proceed).

Репликацияны тексеру:

```bash
docker compose exec postgres_primary psql -U appuser -d projectdb \
  -c "SELECT state, sync_state FROM pg_stat_replication;"
```

## 7. Failover сынағы

```bash
docker compose stop web
docker compose ps
curl -k https://lab.local/health        # instance тек web_replica
docker compose logs --tail=50 nginx

docker compose start web
docker compose ps                       # web қайтадан healthy
```

## 8. Қауіпсіздік

- `.env` және `nginx/certs/*.key` репозиторийде жоқ.
- Тек TLS 1.2 және 1.3 рұқсат етілген.
- web және PostgreSQL порттары host интерфейсіне жарияланбаған.
- `X-Forwarded-For` және `X-Forwarded-Proto` қосымшаға беріледі (Flask-та `ProxyFix`).
- Өндірістік ортада self-signed сертификаттың орнына сенімді CA сертификаты қолданылады.
## 9. Лаб 13: жоба паспорты және Cloudflare Quick Tunnel

### 9.1. Жоба паспорты кестесін құру (migration)

`/admin/project` беті `project_profile` кестесін қолданады. Дерекқор томы бұрыннан бар болса, кестені
қолмен қолдану керек (Primary-де орындалады, standby-ға репликация арқылы өзі көшеді):

```bash
docker compose cp migrations/001_project_profile.sql postgres_primary:/tmp/001.sql
docker compose exec postgres_primary psql -U appuser -d projectdb -f /tmp/001.sql
```

Тексеру (кесте standby-да да көрінеді):

```bash
docker compose exec postgres_standby psql -U appuser -d projectdb -c "\d project_profile"
```

### 9.2. Жоба паспортын толтыру

1. `https://lab.local` сайтына `.env` ішіндегі `ADMIN_EMAIL` және `ADMIN_PASSWORD` мәндерімен админ ретінде кіріңіз.
2. Админ панелінен **Жоба паспорты** бетін ашыңыз (`/admin/project`).
3. Формаға жоба сипаттамасын, нарық талдауын (дереккөз сілтемесі мен жылымен), үш бәсекелесті, TAM/SAM/SOM
   мәнін және MVP қорытындысын (build / pivot / stop) енгізіп, сақтаңыз.

Бетке тек `admin` рөлі қол жеткізе алады: кірмеген пайдаланушы кіру бетіне бағытталады,
қарапайым `user` рөлі `403` жауабын алады.

### 9.3. Cloudflare Quick Tunnel арқылы жариялау

Сайт VPS сатып алмай, уақытша HTTPS сілтемесімен интернетке шығады. Cloudflare аккаунты, домен және қоғамдық IP
керек емес. `cloudflared` жеке контейнер ретінде Nginx-тің ішкі `8080` портына қосылады.
`8080` порты host-қа жарияланбайды.

Архитектура:

```
Интернет → trycloudflare.com HTTPS → cloudflared → Nginx → web / web_replica → PostgreSQL primary ⇒ standby
```

Іске қосу:

```bash
docker compose config
docker compose up -d --build
docker compose restart nginx
docker compose exec nginx nginx -t
docker compose ps
```

Туннель сілтемесін логтан алу:

```bash
docker compose logs cloudflared --tail=50
```

Логтан `https://...trycloudflare.com` түріндегі сілтемені көшіріп алыңыз.

### 9.4. Сыртқы құрылғыдан тексеру

```bash
curl -I https://RANDOM.trycloudflare.com
curl https://RANDOM.trycloudflare.com/health
```

Содан кейін сілтемені телефонда **мобильді интернетпен** (Wi-Fi-сыз) ашып, басты бетті және `/health`
жұмысын тексеріңіз. `/health` жауабында `primary.in_recovery = false`, `standby.in_recovery = true`
және репликация күйі `streaming` болуы керек.

### 9.5. Failover сынағы (туннель арқылы)

```bash
docker compose stop web
curl -I https://RANDOM.trycloudflare.com
docker compose logs --tail=50 nginx
docker compose start web
docker compose ps
```

`web` тоқтаған кезде сайт `web_replica` арқылы ашылуын жалғастырады. Бірінші сұраныста Nginx тоқтаған
серверді анықтағанша (`proxy_connect_timeout 3s`) шамамен 3 секунд кідіріс болуы мүмкін, содан кейін
сұраныс автоматты түрде `web_replica` контейнеріне қайта жіберіледі.

### 9.6. Туннельді тоқтату және шектеулер

Демонстрациядан кейін туннельді тоқтатыңыз:

```bash
docker compose stop cloudflared
```

- Сілтеме уақытша: `cloudflared` қайта іске қосылғанда өзгереді, компьютер өшсе немесе туннель тоқтаса жоғалады.
- Сілтемені білетін кез келген адам сайтты аша алады. Админ беті login және role тексеруімен қорғалған.
- PostgreSQL порты ешқашан жарияланбайды.
- Тұрақты жариялау үшін VPS немесе тегін cloud tier, өз домені және Let's Encrypt сертификаты не
  Cloudflare named tunnel қолданылады.