# Project 03: Containerizing a Multi-Tier Application

A Java web application (vProfile) and the services it depends on, packaged with Docker and started together with Docker Compose. Nginx is the only service exposed to the host.

## Architecture

```mermaid
flowchart LR
    B[Browser] -->|8081| W
    subgraph frontend
        W[web01<br/>Nginx]
    end
    W -->|8080| A[app01<br/>Tomcat]
    subgraph backend
        D[(db01<br/>MySQL)]
        M[mc01 / mc02<br/>Memcached]
        R[rmq01<br/>RabbitMQ]
        E[es01<br/>Elasticsearch]
    end
    A --> D
    A --> M
    A --> R
    A --> E
```

| Service | Image | Role | Published port |
|---|---|---|---|
| `web01` | `nginx:alpine` | Reverse proxy in front of the application | `8081` → `80` |
| `app01` | `vprofile-app:1.0` (built from `Dockerfile`) | Java application on Tomcat 9 | none |
| `db01` | `mysql:8.0` | Database | none |
| `mc01`, `mc02` | `memcached:1.6-alpine` | Cache | none |
| `rmq01` | `rabbitmq:3.8-management` | Message broker | none |
| `es01` | `elasticsearch:5.6.4` | Search | none |

Services reach each other by name over two bridge networks:

| Network | Services |
|---|---|
| `frontend` | `web01`, `app01` |
| `backend` | `app01`, `db01`, `mc01`, `mc02`, `rmq01`, `es01` |

Only `app01` is on both, so Nginx cannot connect to the database or the other backend services.

## Project structure

```
.
├── Dockerfile                  # Multi-stage build of the application
├── docker-compose.yml          # All services, network and volumes
├── .dockerignore               # Limits the build context to pom.xml and src
├── .env.example                # Template for the required variables
├── database/
│   ├── schema.sql              # Tables, loaded first
│   └── demo-user.sql           # One demo login, loaded second
├── docker/nginx/default.conf   # Reverse proxy configuration
├── screenshots/                # Test evidence used in this README
├── pom.xml
└── src/
```

## How to run

Requires Docker with the Compose plugin.

1. Get the code:

   ```bash
   git clone https://github.com/mayadaouida/Multi-Tier-Containerization-Project.git
   cd Multi-Tier-Containerization-Project
   ```

2. Create the environment file, then set your own values in it:

   ```bash
   cp -n .env.example .env
   ```

3. Build the image and start everything:

   ```bash
   docker compose up -d --build
   ```

   The first start can take several minutes. In the lab VM, a new database needed about 3.5 minutes to become healthy. The `db01` health check allows for this.

4. Check the containers:

   ```bash
   docker compose ps
   ```

5. Open `http://localhost:8081`, or `http://192.168.56.40:8081` when Docker runs in the lab VM.

To stop the project and keep its data, run `docker compose down`. Adding `-v` also deletes the database, RabbitMQ and Elasticsearch volumes.

## Design decisions

- **Multi-stage build.** Maven compiles the WAR in the first stage. The final image has only Tomcat, a JRE and the WAR, without Maven or the source code.
- **Non-root application.** Tomcat runs as the `tomcat` user (UID 10001). That user can write only to the folders that Tomcat and file uploads need.
- **Network isolation.** The `frontend` and `backend` networks limit each service to the ones it needs. If Nginx were compromised, it would have no direct path to the data services.
- **Startup order.** `app01` waits until MySQL, RabbitMQ and Elasticsearch pass their health checks, because a started container is not always ready for connections.
- **One entry point.** Only Nginx publishes a port. The database and the other backend services are not reachable from the host network by a published port.
- **Persistent data.** MySQL, RabbitMQ and Elasticsearch use named volumes, so data survives when containers are recreated.
- **Automatic database setup.** MySQL runs `schema.sql` and then `demo-user.sql` the first time it starts with an empty volume. It skips both when data already exists. The `admin_vp` user in the second file is demo data, not for production use.
- **Configuration outside the code.** Credentials used by Compose come from `.env`, which must not be committed.

## Test results

| Check | Command | Result |
|---|---|---|
| All 7 containers are running | `docker compose ps` | Passed: all 7 up; `db01`, `rmq01` and `es01` healthy |
| Site responds through Nginx | `curl -sL -o /dev/null -w '%{http_code} %{url_effective}\n' http://localhost:8081` | Passed: `/` redirects to `/login`, which returns `200` on port 8081 |
| Database tables exist | `SHOW TABLES;` in `db01` | Passed: `role`, `user`, `user_role` |
| Demo user is loaded | `SELECT username FROM user;` in `db01` | Passed: 1 user, `admin_vp` |
| A new, empty database gets the demo user | Temporary copy of `db01` with its own volume | Passed: `admin_vp` loaded with the full table |
| Application image is built | `docker images vprofile-app` | Passed: `vprofile-app:1.0`, 486 MB on disk (158 MB content size) |
| Application does not run as root | `docker compose exec app01 id` | Passed: `uid=10001(tomcat)` |
| Nginx cannot reach the data services | `nc -z` from `web01` to each service | Passed: only `app01` is reachable |
| Login works | Browser and `curl`, as `admin_vp` | Passed: opens `/welcome` on port 8081 |

## Problems solved

### 1. Nginx kept restarting

`web01` was in a restart loop with this error:

```
[emerg] unknown directive "upstream" in /etc/nginx/conf.d/default.conf:1
```

The directive was spelled correctly.

The file began with a UTF-8 byte order mark (`ef bb bf`), an invisible marker that some Windows editors add. Nginx read it as part of the first word. Removing it and recreating the container fixed the problem:

```bash
sed -i '1s/^\xEF\xBB\xBF//' docker/nginx/default.conf
docker compose up -d --force-recreate --no-deps web01
```

### 2. The redirect lost its port

Opening `http://localhost:8081` redirected to `http://localhost/login`, without the port, so the page did not load. Nginx was passing `$host`, which does not include the port, and the application built the redirect from it. The fix in `docker/nginx/default.conf` was to pass the original header:

```nginx
proxy_set_header Host $http_host;
```

### 3. No user could log in

The `user` table was empty because Compose loaded only `schema.sql`. Importing `accountsdb.sql` added the `admin_vp` user, but it also replaced the `user` table with an older version that has only four columns. Login then failed with a generic "username and password is invalid" message, while the application log showed the real cause:

```
Unknown column 'user0_.dateOfBirth' in 'field list'
```

The missing columns were added back to match the application's `User` class, and login now redirects to `/welcome`. For new databases, `demo-user.sql` inserts only the demo user and leaves the tables from `schema.sql` unchanged:

```yaml
- ./database/demo-user.sql:/docker-entrypoint-initdb.d/02-demo-user.sql:ro
```

## Screenshots

**All containers running**

![All containers running](screenshots/01-compose-ps.png)

**HTTP 200 through Nginx**

![HTTP 200 through Nginx](screenshots/02-curl-200.png)

**Login page**

![Login page](screenshots/03-login-page.png)

**Logged in as admin_vp**

![Logged in as admin_vp](screenshots/04-logged-in.png)

**Database tables and user count**

![Database tables and user count](screenshots/05-database.png)

**Application image**

![Application image](screenshots/06-image.png)

**Non-root user and network isolation**

![Non-root user and network isolation](screenshots/07-security.png)
