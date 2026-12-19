# quez Helm chart: design

> **Status:** renders, lints and validates (kubeconform). Not installed anywhere yet. It is a copy of the holidays chart (github.com/ganchdev/holidays, `chart/`, whose CHART.md explains every template in depth), adapted to Quez. This file only covers what is specific to Quez.

The chart describes *what Quez needs*. Where it runs (hostname, disk size, version) is decided by the node01 repo (`apps/quez/values.yaml`). This repo is public: **no hostnames, emails, IPs or secrets here.**

```sh
helm lint chart --set ingress.host=quez.example.com
helm template quez chart -n quez --set ingress.host=quez.example.com
```

## Objects

| Template | Object | Notes |
|---|---|---|
| `configmap.yaml` | ConfigMap `quez-env` | `env` + `APP_HOST=https://<ingress.host>` |
| `deployment.yaml` | Deployment `quez-web` | Puma + Solid Queue plugin, `Recreate`, 1 replica |
| `service.yaml` | Service `quez-web` | 80 → `http` (3000) |
| `ingress.yaml` | Ingress `quez` | Traefik, cert-manager TLS in `quez-tls` |
| `pvc.yaml` | PVC `quez-storage` | pre-install/upgrade hook, `resource-policy: keep`, `lookup` guard |
| `migrate-job.yaml` | Job `quez-migrate` | `bin/rails db:prepare`, pre-install/upgrade hook |

## Quez-specific decisions

- **One pod, Recreate.** All four SQLite databases (primary, cache, queue, cable) and Active Storage uploads live on one volume at `/rails/storage`. `strategy: Recreate` guarantees the old pod is gone before the new one starts, so two Puma + Solid Queue stacks never share the files. A deploy costs a few seconds of downtime.
- **Jobs run inside Puma** (`SOLID_QUEUE_IN_PUMA=true`). `PlayGameQuestionJob` drives every live question (reading → answering → completed + per-second timer), so jobs are essential. In Puma they share the pod and volume. **Don't deploy during a live game:** a restart stops the job playing the current question. Solid Queue releases it on shutdown and the new pod runs it again, but `PlayGameQuestionJob` only proceeds from `idle` (compare-and-set, so it can't double-score), so a question already in `reading`/`answering` stays stuck there. That's app behaviour, not the chart's.
- **Threads and pool.** `RAILS_MAX_THREADS=5` sets Puma's threads and the Active Record pool (`config/database.yml`). Keep it at 5 or more: a Solid Queue worker needs 3 threads + 2 connections. `JOB_CONCURRENCY=1` = one worker process of 3 threads = at most 3 questions playing at once across all games. Raise it (and web's memory) if more simultaneous games are needed.
- **Migrations** run in the hook Job, not the entrypoint (the entrypoint only migrates for `./bin/rails server`; the chart runs `bundle exec puma`). `db:prepare` creates the cache/queue/cable DBs on a fresh volume. `db/seeds.rb` returns early in production, so nothing is seeded.
- **Websockets.** Turbo Streams use Action Cable (`/cable`, Solid Cable). Traefik proxies websocket upgrades by default. Action Cable's same-origin check passes because `assume_ssl` makes Rails see `https://<host>`, matching the browser's `Origin`.
- **Health.** `GET /up` for startup, readiness and liveness probes. `assume_ssl = true` keeps the plain-HTTP probe from being redirected by `force_ssl`.

## Secret (`existingSecret`, default `quez-secrets`)

Created outside the chart (node01: fnox profile `quez` → kubectl). Keys:

| Key | Read by |
|---|---|
| `SECRET_KEY_BASE` | Rails (takes precedence over `credentials.yml.enc`, so no `RAILS_MASTER_KEY` is needed) |
| `GITHUB_KEY`, `GITHUB_SECRET` | `config/initializers/omniauth.rb` (GitHub login) |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | `config/initializers/omniauth.rb` (Google login) |

OAuth callback URLs are `https://<host>/auth/github/callback` and `https://<host>/auth/google_oauth2/callback`; both must be registered with the providers.

## Concurrency knobs (`env`)

| Key | Default | What it does | Rule |
|---|---|---|---|
| `env.RAILS_MAX_THREADS` | `"5"` | Puma threads, and the Active Record pool of every process (`config/database.yml`) | pool >= worker threads + 2. Worker threads are 3 (`config/queue.yml`), so keep it at **5 or more** |
| `env.JOB_CONCURRENCY` | `"1"` | Solid Queue worker processes, 3 threads each | Simultaneous live questions = 3 × this. Raise web's memory limit along with it |

Override from node01, e.g. `env: { JOB_CONCURRENCY: "2" }`. Helm merges maps, so the other env keys are kept.

## Values owned by node01

`image.tag`, `existingSecret`, `persistence.size`, `persistence.storageClass`, `ingress.host`, `ingress.clusterIssuer`. Everything else is a chart default.
