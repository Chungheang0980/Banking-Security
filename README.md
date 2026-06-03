# SecureBG Banking Web

SecureBG Banking Web is a Docker-ready banking demo built with Flask, XML-RPC services, SQLite, encrypted login tickets, password hashing, profile management, transaction history, and rule-based fraud detection.

The project is split into three running services:

- `web`: browser-facing Flask application
- `auth`: XML-RPC authentication service
- `bank`: XML-RPC banking service

The browser never talks directly to `auth` or `bank`. It only talks to the web app. The web app then calls the backend services through XML-RPC.

## Features

- Customer registration and login
- Separate login password and action password
- Fernet encrypted login tickets
- Password hashing with Werkzeug
- Profile and profile picture management
- Dashboard with account balance, status, risk score, and recent transactions
- Deposit, withdraw, and transfer workflows
- Action password checks for withdraw and transfer
- Transaction history with IDs, balances, status, fraud flag, and risk score
- Rule-based fraud detection
- Audit logging for important actions
- Admin-only browser backend monitor at `/backend`
- Docker Compose setup with named volumes for data and uploads

## Project Structure

```text
.
├── Dockerfile              # Builds the Python application image
├── docker-compose.yml      # Runs web, auth, bank, and shared volumes
├── Makefile                # Short commands for running and managing Docker
├── run-docker.sh           # One-command startup helper
├── requirements.txt        # Python dependencies
├── README.md               # Project guide
├── web_app.py              # Flask web UI, routes, backend monitor, RPC client calls
├── auth_service.py         # Authentication XML-RPC service
├── banking_server.py       # Banking XML-RPC service
├── database.py             # SQLite schema, migrations, reads, and writes
├── fraud_detection.py      # Rule-based transaction risk checks
├── security.py             # Fernet tickets, Flask secret, password hashing helpers
├── app_logging.py          # Shared structured logging to stdout and runtime.log
├── templates/              # Jinja HTML pages
│   ├── base.html
│   ├── backend.html
│   ├── dashboard.html
│   ├── login.html
│   └── ...
└── static/                 # CSS, JavaScript, and images
    ├── style.css
    ├── app.js
    └── bank-image/
```

Docker stores runtime files in named volumes, not in the project folder:

```text
bg-secure-banking-master_banking_data      # banking.db, secret.key, runtime.log
bg-secure-banking-master_banking_uploads   # uploaded profile pictures
```

## System Architecture

```text
Browser
  |
  | HTTP
  v
Web Service
Flask + Gunicorn
container: web:5000
host: http://127.0.0.1:5001
  |
  | XML-RPC login/register
  v
Auth Service
container: auth:8001
  |
  | SQLite reads/writes
  v
Shared Docker Volume: /data/banking.db

Web Service
  |
  | XML-RPC banking actions
  v
Bank Service
container: bank:8002
  |
  | SQLite reads/writes + fraud checks
  v
Shared Docker Volume: /data/banking.db
```

The services communicate inside Docker by service name:

```yaml
AUTH_RPC_URL: http://auth:8001
BANK_RPC_URL: http://bank:8002
```

On your computer, you only open the web app:

```text
http://127.0.0.1:5001
```

## How Services Communicate

### 1. Registration Flow

1. User opens `/register` in the browser.
2. Browser submits the form to Flask in `web_app.py`.
3. Flask validates basic form fields.
4. Flask sends an XML-RPC request to `auth.register_user(registration_data)`.
5. `auth_service.py` validates the registration again.
6. `auth_service.py` hashes the login password and action password.
7. `auth_service.py` calls `database.py` to create:
   - user row
   - customer profile row
   - bank account row
   - audit log row
8. `auth` returns a success or failure response to Flask.
9. Flask shows the result to the user.

### 2. Login Flow

1. User submits username and password on `/login`.
2. Flask sends XML-RPC request to `auth.login(username, password)`.
3. `auth_service.py` loads the user from SQLite.
4. `security.py` verifies the submitted password against the stored hash.
5. If valid, `security.py` creates an encrypted Fernet login ticket.
6. `auth` returns the ticket to Flask.
7. Flask stores the ticket and username in the browser session cookie.
8. User is redirected to `/dashboard`.

### 3. Dashboard Flow

1. Browser requests `/dashboard`.
2. Flask checks that a session ticket exists and can be decrypted.
3. Flask sends XML-RPC request to `bank.get_dashboard_summary(ticket)`.
4. `banking_server.py` decrypts and validates the ticket.
5. `banking_server.py` loads account, profile, recent transactions, and risk score.
6. `bank` returns summary data to Flask.
7. Flask renders `templates/dashboard.html`.

### 4. Deposit Flow

1. User submits an amount on `/deposit`.
2. Flask validates that the amount is greater than zero.
3. Flask calls `bank.deposit(ticket, amount)` through XML-RPC.
4. `banking_server.py` validates the ticket.
5. `banking_server.py` locks the banking operation with `bank_lock`.
6. `banking_server.py` loads the account from SQLite.
7. `fraud_detection.py` checks the transaction risk.
8. `database.py` updates the account balance.
9. `database.py` inserts a transaction row and audit log.
10. `bank` returns the new balance and risk data to Flask.
11. Flask redirects back to the dashboard.

### 5. Withdraw Flow

1. User submits amount and action password on `/withdraw`.
2. Flask calls `bank.withdraw(ticket, amount, action_password)`.
3. `banking_server.py` validates the ticket.
4. `banking_server.py` verifies the action password against `action_password_hash`.
5. `banking_server.py` checks account status and available balance.
6. `fraud_detection.py` checks risk.
7. `database.py` updates balance, transaction history, and audit logs.
8. `bank` returns result to Flask.

### 6. Transfer Flow

1. User submits receiver username, amount, and action password on `/transfer`.
2. Flask calls `bank.transfer(ticket, receiver_username, amount, action_password)`.
3. `banking_server.py` validates the ticket and action password.
4. `banking_server.py` loads sender and receiver accounts.
5. `banking_server.py` checks sufficient balance and receiver status.
6. `fraud_detection.py` checks transfer risk and daily limit.
7. `database.py` subtracts money from sender and adds money to receiver.
8. `database.py` inserts `TRANSFER_OUT` and `TRANSFER_IN` transaction rows.
9. `bank` returns result to Flask.

### 7. Backend Monitor Flow

1. Admin logs in with an account whose `users.role` is `admin`.
2. Admin opens `/backend`.
3. Flask checks the session ticket and user role.
4. Flask calls:
   - `auth.health_check()`
   - `bank.health_check()`
   - `database.table_counts()`
5. Flask reads recent lines from `/data/runtime.log`.
6. Browser displays service health, database counters, and logs.
7. JavaScript refreshes `/api/backend/status` every 4 seconds.

## Application Pages

| Page | Route | Description |
| --- | --- | --- |
| Login | `/login` | Customer login page |
| Register | `/register` | Customer registration page |
| Dashboard | `/dashboard` | Account balance, risk score, recent transactions |
| Deposit | `/deposit` | Add money to account |
| Withdraw | `/withdraw` | Withdraw money with action password |
| Transfer | `/transfer` | Send money to another user |
| History | `/history` | View all transactions |
| Fraud Report | `/fraud` | View suspicious transactions and risk reasons |
| Profile | `/profile` | View profile and account details |
| Edit Profile | `/profile/edit` | Update profile fields and profile picture |
| Backend Monitor | `/backend` | Admin-only service health, database counters, and logs |
| About | `/about` | Project information |
| Logout | `/logout` | Clear session and return to login |

## Backend Services

### Authentication Service

File:

```text
auth_service.py
```

Docker service:

```text
auth
```

Container URL:

```text
http://auth:8001
```

Main XML-RPC methods:

- `register_user(registration_data)`
- `login(username, password)`
- `health_check()`

Main responsibilities:

- normalize usernames
- validate registration fields
- hash login and action passwords
- create user profile and account records
- verify login password
- create encrypted login tickets
- write audit logs

### Banking Service

File:

```text
banking_server.py
```

Docker service:

```text
bank
```

Container URL:

```text
http://bank:8002
```

Main XML-RPC methods:

- `get_dashboard_summary(ticket)`
- `deposit(ticket, amount)`
- `withdraw(ticket, amount, action_password)`
- `transfer(ticket, receiver_username, amount, action_password)`
- `view_transaction_history(ticket)`
- `detect_fraud(ticket)`
- `get_user_profile(ticket)`
- `update_user_profile(ticket, profile_data)`
- `trust_fraud_report(ticket)`
- `health_check()`

Main responsibilities:

- validate encrypted login tickets
- protect write operations with a lock
- check account status
- verify action password for sensitive actions
- run fraud checks
- update balances
- write transaction rows and audit logs

### Database Layer

File:

```text
database.py
```

Docker path:

```text
/data/banking.db
```

Main responsibilities:

- create missing tables
- add missing columns for simple migrations
- create users, profiles, accounts, transactions, and audit logs
- read balances, profiles, history, and counters

Tables:

```text
users
customer_profiles
accounts
transactions
audit_logs
```

### Security Layer

File:

```text
security.py
```

Main responsibilities:

- create or load `/data/secret.key`
- encrypt login tickets with Fernet
- decrypt and validate ticket expiry
- hash passwords
- verify passwords
- derive a stable Flask secret from the Fernet key

### Fraud Detection Layer

File:

```text
fraud_detection.py
```

Fraud rules include:

- amount greater than `500`
- amount greater than three times the user average
- at least five transactions within one minute
- withdraw or transfer drops balance by more than `80%`
- too many different transfer receivers quickly
- transfer exceeds daily transfer limit
- account status is not active

## Logging

All services write structured logs to stdout and to:

```text
/data/runtime.log
```

The backend monitor reads that file and shows recent log lines in the browser.

Log components:

- `[WEB]`: browser route handling and RPC calls from Flask
- `[AUTH_RPC]`: registration and login workflow
- `[BANK_RPC]`: banking workflow and ticket validation
- `[FRAUD]`: fraud rule checks
- `[DB]`: SQLite reads and writes

Docker Compose currently enables demo logging:

```yaml
APP_LOG_SENSITIVE: "1"
APP_LOG_DETAIL: summary
```

`APP_LOG_SENSITIVE: "1"` is useful for demonstrations but can print sensitive values such as ticket details and password hash information. Disable it for non-demo usage.

## How To Run With Docker

Docker is the recommended way to run this project.

### Step 1: Open the project folder

```bash
cd /path/to/BG-Secure-Banking-master
```

### Step 2: Start the project

Use the helper script:

```bash
./run-docker.sh
```

Or use Make:

```bash
make up
```

Or use Docker Compose directly:

```bash
docker compose up --build -d
```

### Step 3: Open the web app

```text
http://127.0.0.1:5001
```

### Step 4: Open the backend monitor

Log in as the Docker demo admin:

```text
username: admin
password: Admin123!
action password: Action123!
```

Then open:

```text
http://127.0.0.1:5001/backend
```

Use this page to confirm:

- web service is running
- auth service is running
- bank service is running
- database is connected
- transaction/user/account counters update
- runtime logs are being written

### Step 5: Watch terminal logs

```bash
make logs
```

Equivalent Docker command:

```bash
docker compose logs -f web auth bank
```

### Step 6: Check service status

```bash
make status
```

Equivalent Docker command:

```bash
docker compose ps
```

### Step 7: Stop containers

```bash
make down
```

Equivalent Docker command:

```bash
docker compose down
```

### Step 8: Reset all Docker demo data

This removes the database, secret key, runtime log, and uploaded profile pictures from Docker volumes.

```bash
make reset
```

Equivalent Docker command:

```bash
docker compose down -v
```

Then start again:

```bash
make up
```

## How To Run Locally Without Docker

Docker is easier, but local mode is possible.

### Step 1: Create a virtual environment

```bash
python -m venv .venv
```

### Step 2: Activate it

macOS/Linux:

```bash
source .venv/bin/activate
```

Windows PowerShell:

```powershell
.venv\Scripts\Activate.ps1
```

### Step 3: Install dependencies

```bash
pip install -r requirements.txt
```

### Step 4: Start auth service

Open terminal 1:

```bash
python auth_service.py
```

### Step 5: Start banking service

Open terminal 2:

```bash
python banking_server.py
```

### Step 6: Start web service

Open terminal 3:

```bash
python web_app.py
```

### Step 7: Open the app

```text
http://127.0.0.1:5000
```

Local mode stores runtime files in the project folder:

```text
banking.db
secret.key
runtime.log
static/uploads/
```

These files are ignored by Git.

## Demo Steps

1. Open `http://127.0.0.1:5001`.
2. Register user `alice`.
3. Use different values for login password and action password.
4. Register user `bob`.
5. Log in as `admin` in another browser tab.
6. Open `/backend` as admin to watch backend activity.
7. Log in as `alice`.
8. Deposit money into Alice's account.
9. Withdraw money using Alice's action password.
10. Transfer money from `alice` to `bob`.
11. Open transaction history.
12. Open fraud report.
13. Try a large transfer or withdrawal to trigger fraud detection.
14. Watch `/backend` as admin to see RPC calls, database writes, and fraud checks.

## Common Commands

```bash
make up       # build and start containers
make status   # show running containers
make logs     # follow combined logs
make down     # stop containers
make reset    # stop containers and delete Docker volumes
make rebuild  # rebuild image and restart containers
```

## Troubleshooting

### Port 5001 is already in use

Edit `docker-compose.yml` and change:

```yaml
ports:
  - "5001:5000"
```

For example:

```yaml
ports:
  - "5050:5000"
```

Then run:

```bash
make rebuild
```

Open:

```text
http://127.0.0.1:5050
```

### Authentication Service is not running

Check containers:

```bash
make status
```

Check logs:

```bash
make logs
```

Restart:

```bash
make rebuild
```

### Banking Service is not running

Check `/backend`. If `BANK` is red, inspect logs:

```bash
docker compose logs -f bank
```

### Invalid or expired token

Log out and log in again. Login tickets expire after the configured ticket lifetime in `security.py`.

### Reset database

For Docker:

```bash
make reset
make up
```

For local mode:

1. Stop all three Python services.
2. Delete `banking.db`.
3. Delete `secret.key` only if you also want to invalidate all old tickets.
4. Start the services again.

## Notes

- Docker web service runs with Gunicorn, not Flask's development server.
- Auth and bank services use Python XML-RPC servers.
- SQLite is shared through the Docker named volume mounted at `/data`.
- The backend monitor is admin-only and is for demo and learning visibility.
- Docker seeds a default demo admin account from `ADMIN_USERNAME`, `ADMIN_PASSWORD`, and `ADMIN_ACTION_PASSWORD` in `docker-compose.yml`.
- Sensitive demo logging is enabled in Docker Compose. Disable `APP_LOG_SENSITIVE` for non-demo use.

  - Username: admin 
  - Password: Admin123!
  - Action password: Action123!