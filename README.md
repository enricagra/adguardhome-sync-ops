# 🛡️ AdGuard Home Dual-Node Synchronization & Automated Operations (`adguardhome-sync-ops`)

Production-ready architecture, automated deployment files, and operational management scripts for maintaining high-availability DNS filtering and local rewrite parity across primary and secondary AdGuard Home instances.

---

## 📐 System Architecture & Topology

```text
               +-------------------------------------+
               |       Primary DNS Controller        |
               |       IP: 192.168.88.3:80           |
               | (Source of Truth for Rewrites/Rules)|
               +------------------+------------------+
                                  |
                                  | HTTP REST API
                                  v
+---------------------------------+---------------------------------+
|                    Sync Controller Node                           |
|                    IP: 192.168.88.60:8080                         |
|  Container Engine: adguardhome-sync (v0.10.2)                     |
|  Operational Master Script: /usr/local/bin/adg-ops.sh             |
+---------------------------------+---------------------------------+
                                  |
                                  | HTTP REST API (Replication)
                                  v
               +-------------------------------------+
               |       Replica DNS Node              |
               |       IP: 192.168.88.33:80          |
               | (Read-Only Mirror / Failover Node)  |
               +-------------------------------------+

Flow Breakdown

Source of Truth: All DNS Rewrites, Access Lists, Whitelists, and Filters are managed strictly on the Primary Node (192.168.88.3).

Replication Layer: The Sync Controller (192.168.88.60) executes state sync via adguardhome-sync every 2 hours or on-demand.

Automated Maintenance: adg-ops.sh checks for official engine updates via /control/version.json and triggers seamless upgrades via POST requests.

Resolution Audit: Verification checks hit port 5353 directly on both nodes to bypass local OS resolver caching and confirm matching record IP bindings.

📂 Repository Structure & File Explanations

Plaintext
adguardhome-sync-ops/
├── README.md                           # Comprehensive documentation & operational runbook
├── config/
│   └── adguardhome-sync.example.yaml   # Validated v0.10.2 YAML schema configuration template
├── scripts/
│   └── adg-ops.sh                      # Master bash operation script (Sync, Update, Audit)
└── systemd/
    └── adg-autoupdate.cron             # Standalone cron schedule definition
🔍 Detailed Explanation of Each File
1. config/adguardhome-sync.example.yaml
Purpose: Served as the template configuration for the adguardhome-sync tool (v0.10.2).

Key Specs:

dns.serverConfig: false: Crucial flag disabled to avoid HTTP 400 Bad Request execution failures during sync caused by network interface name mismatches between primary and replica hosts.

api.darkMode: true: Strictly defined as a boolean data type to comply with the updated v0.10.2 schema rules.

2. scripts/adg-ops.sh
Purpose: The "One script to rule them all" master bash script designed to unify operational tasks into concise execution flags.

Core Functions:

cmd_sync (./adg-ops.sh sync): Issues an instant HTTP POST request to the adguardhome-sync API endpoint (http://192.168.88.60:8080/api/sync) for immediate manual synchronization.

cmd_update (./adg-ops.sh update): Connects to the /control/version.json endpoint of both DNS nodes. If a new version is detected and can_autoupdate is true, it automatically sends a POST trigger to /control/update.

cmd_audit (./adg-ops.sh audit): Uses dig directly against port 5353 on both Primary (192.168.88.3) and Secondary (192.168.88.33) to verify that critical internal hostnames return identical IP addresses.

cmd_install_cron (./adg-ops.sh install-cron): Automatically appends the daily execution schedule (30 3 * * *) to the host crontab.

3. systemd/adg-autoupdate.cron
Purpose: Defines the standard off-peak schedule (3:30 AM daily) for running the full pipeline (./adg-ops.sh all).

🔐 Security & Credential Isolation

To prevent credential leakage in version control:

All repository files use standardized environment placeholders (<ORIGIN_USERNAME>, <ADGUARD_PASSWORD>).

Live runtime credentials are stored in a restricted environment file on the controller host:

Bash
sudo touch /etc/default/adg-ops
sudo chmod 600 /etc/default/adg-ops
Add your environment key-value pairs inside /etc/default/adg-ops:

Bash

ADG_USER="your_admin_user"
ADG_PASS="your_secure_password"
🛠️ Deployment Runbook
Set Script Execution Permissions:

Bash

chmod +x scripts/adg-ops.sh
Deploy Local Credentials:
Configure /etc/default/adg-ops on the target host as detailed in the security section.

Execute Full Pipeline (Update -> Sync -> Audit):

Bash

./scripts/adg-ops.sh all
Schedule Daily Off-Peak Runs:

Bash
./scripts/adg-ops.sh install-cron
