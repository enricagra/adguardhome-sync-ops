# 🛡️ adguardhome-sync-ops

> Dual-node AdGuard Home synchronization and automated operations: high-availability DNS filtering with local rewrite parity between a primary and a secondary instance.

![AdGuard Home](https://img.shields.io/badge/AdGuard_Home-Primary%2BReplica-68BC71?logo=adguard&logoColor=white)
![adguardhome-sync](https://img.shields.io/badge/adguardhome--sync-v0.10.2-blue)
![Shell](https://img.shields.io/badge/script-bash-4EAA25?logo=gnubash&logoColor=white)

Production-ready architecture, deployment files, and operational scripts for keeping a primary and a secondary AdGuard Home instance in sync.

---

## 📑 Table of Contents

- [Architecture](#-architecture)
- [Repository Structure](#-repository-structure)
- [File Reference](#-file-reference)
- [Security & Credentials](#-security--credentials)
- [Deployment Runbook](#-deployment-runbook)
- [Command Reference](#-command-reference)

---

## 📐 Architecture

```text
              ┌─────────────────────────────────────┐
              │        Primary DNS Controller       │
              │         192.168.88.3:80             │
              │ (Source of truth: rewrites & rules) │
              └──────────────────┬──────────────────┘
                                 │ HTTP REST API
                                 ▼
┌────────────────────────────────────────────────────────────────┐
│                      Sync Controller Node                      │
│                       192.168.88.60:8080                       │
│   Container: adguardhome-sync (v0.10.2)                        │
│   Ops script: /usr/local/bin/adg-ops.sh                        │
└──────────────────┬─────────────────────────────────────────────┘
                   │ HTTP REST API (replication)
                   ▼
              ┌─────────────────────────────────────┐
              │          Replica DNS Node           │
              │         192.168.88.33:80            │
              │   (Read-only mirror / failover)     │
              └─────────────────────────────────────┘
```

### Node Summary

| Role | Address | Function |
|------|---------|----------|
| **Primary** | `192.168.88.3:80` | Source of truth for rewrites, access lists, whitelists, and filters |
| **Sync Controller** | `192.168.88.60:8080` | Runs `adguardhome-sync` (v0.10.2) and `adg-ops.sh` |
| **Replica** | `192.168.88.33:80` | Read-only mirror and failover node |

### How It Works

| Layer | Behavior |
|-------|----------|
| **Source of truth** | All DNS rewrites, access lists, whitelists, and filters are managed **only** on the Primary (`192.168.88.3`). |
| **Replication** | The Sync Controller runs `adguardhome-sync` every **2 hours**, or on demand. |
| **Maintenance** | `adg-ops.sh` checks `/control/version.json` for engine updates and triggers upgrades via POST. |
| **Resolution audit** | Checks query port `5353` directly on both nodes, bypassing local OS resolver caching, to confirm matching IP bindings. |

---

## 📂 Repository Structure

```text
adguardhome-sync-ops/
├── README.md                           # Documentation and operational runbook
├── config/
│   └── adguardhome-sync.example.yaml   # Validated v0.10.2 config template
├── scripts/
│   └── adg-ops.sh                      # Master script (sync, update, audit)
└── systemd/
    └── adg-autoupdate.cron             # Standalone cron schedule definition
```

---

## 🔍 File Reference

### 1. `config/adguardhome-sync.example.yaml`

Template configuration for `adguardhome-sync` (v0.10.2).

| Setting | Value | Why it matters |
|---------|-------|----------------|
| `dns.serverConfig` | `false` | Prevents **HTTP 400 Bad Request** failures during sync caused by network interface name mismatches between primary and replica hosts. |
| `api.darkMode` | `true` | Must be a strict **boolean** to comply with the v0.10.2 schema. |

### 2. `scripts/adg-ops.sh`

The "one script to rule them all": a master bash script that unifies operational tasks behind simple flags.

| Command | Function |
|---------|----------|
| `sync` | Sends an instant `POST` to `http://192.168.88.60:8080/api/sync` for immediate manual synchronization. |
| `update` | Queries `/control/version.json` on both nodes. If a new version exists and `can_autoupdate` is `true`, sends a `POST` to `/control/update`. |
| `audit` | Uses `dig` against port `5353` on the Primary (`192.168.88.3`) and Secondary (`192.168.88.33`) to verify that critical internal hostnames return identical IPs. |
| `install-cron` | Appends the daily schedule (`30 3 * * *`) to the host crontab. |
| `all` | Runs the full pipeline: **Update → Sync → Audit**. |

### 3. `systemd/adg-autoupdate.cron`

Defines the off-peak schedule (**03:30 daily**) for running the full pipeline (`adg-ops.sh all`).

---

## 🔐 Security & Credentials

To prevent credential leakage into version control:

- All repository files use placeholders such as `<ORIGIN_USERNAME>` and `<ADGUARD_PASSWORD>`.
- Live runtime credentials live in a restricted environment file on the controller host.

**1. Create the file with restricted permissions:**

```bash
sudo touch /etc/default/adg-ops
sudo chmod 600 /etc/default/adg-ops
```

**2. Add your credentials to `/etc/default/adg-ops`:**

```bash
ADG_USER="your_admin_user"
ADG_PASS="your_secure_password"
```

> ⚠️ **Never** commit `/etc/default/adg-ops` or any real credentials to the repository.

---

## 🛠️ Deployment Runbook

### Step 1: Make the script executable

```bash
chmod +x scripts/adg-ops.sh
```

### Step 2: Deploy local credentials

Configure `/etc/default/adg-ops` on the target host as described in [Security & Credentials](#-security--credentials).

### Step 3: Run the full pipeline (Update → Sync → Audit)

```bash
./scripts/adg-ops.sh all
```

### Step 4: Schedule daily off-peak runs

```bash
./scripts/adg-ops.sh install-cron
```

---

## ⌨️ Command Reference

```bash
./scripts/adg-ops.sh sync          # Trigger immediate sync
./scripts/adg-ops.sh update        # Check and apply AdGuard Home updates
./scripts/adg-ops.sh audit         # Verify DNS record parity on both nodes
./scripts/adg-ops.sh install-cron  # Install the daily 03:30 cron job
./scripts/adg-ops.sh all           # Update -> Sync -> Audit
```
