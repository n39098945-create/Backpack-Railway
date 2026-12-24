<p align="center"><b>English</b> · <a href="README_FA.md">فارسی</a></p>

# Backpack-Railway

Run the **BackPack** tunnel together with Xray on **Railway** or **Fly.io**: either with the **Sanaei / 3x-ui** panel in the same container, or as a **Rebecca node** that you manage from your own Rebecca panel (for example on your Iran server). **Fork** this project, deploy your fork, and put your tunnel's setup link in a variable. That's it.

On Fly.io the same app can also run the ten **[SlipGate](#slipgate)** tunnels, with their own separate connections.

> Based on BackPack by Amin Mohammadi (AminMGMT)
> https://github.com/AminMGMT/BackPack

This repository is **unofficial** and is not BackPack itself: at build time it only downloads the official BackPack release binary and verifies its checksum. 3x-ui comes from the official `ghcr.io/mhsanaei/3x-ui` image; the Rebecca node and the Xray it runs are downloaded from their official releases at pinned versions, and checksum-verified. See [License and credits](#license-and-credits).

| Platform | Status | Start here |
|---|---|---|
| **Railway** | Works out of the box | [Install in 5 steps](#install-in-5-steps) |
| **Fly.io** | Works with the included GitHub Action or `fly-deploy.sh` | [Fly.io](#flyio) |
| **Blitz.cloud** | Not allowed by its terms | [Blitz.cloud](#blitzcloud) |
| **SlipGate** (optional) | Fly.io only | [SlipGate](#slipgate) |

## Contents

- [What does this project do?](#what-does-this-project-do)
- [Install in 5 steps](#install-in-5-steps)
- [Railway with GitHub Actions](#railway-with-github-actions)
- [Updating your fork](#updating-your-fork)
- [Variables](#variables)
- [Sanaei panel or Rebecca node](#sanaei-panel-or-rebecca-node)
- [Testing the connection](#testing-the-connection)
- [Port forwarding](#port-forwarding)
- [Persistence](#persistence)
- [Costs](#costs)
- [Fly.io and Blitz.cloud](#flyio-and-blitzcloud)
- [SlipGate](#slipgate)
- [Security](#security)
- [Troubleshooting](#troubleshooting)
- [Technical details](#technical-details)
- [License and credits](#license-and-credits)

---

## What does this project do?

BackPack is a tunnel between an **Iran server** and a **foreign (kharej) server**. Here the foreign server is this container, running on Railway or Fly.io. You create the tunnel on the Iran server, copy its **Setup Link** (`backpack://…`), and hand it to the platform. The container then connects to Iran by itself and keeps the tunnel up. Because the container is the one that opens the connection, the platform does not have to expose any port for the tunnel.

Four things run inside the container:

| What | Role |
|---|---|
| BackPack tunnel | Built from `TUNNEL_LINK`; delivers traffic to your inbounds (and, in node mode, your Rebecca panel's connection to the node) |
| Xray panel or node | **3x-ui** (default; the panel for creating inbounds, port `2053`) or a **Rebecca node** (no panel), chosen with [`XRAY_PANEL`](#sanaei-panel-or-rebecca-node) |
| BackPack web panel | Tunnel status and logs, port `7777`, served only under a secret path |
| BackPack watchdog | Brings a tunnel back up if it drops |

With [SlipGate](#slipgate) on (Fly.io only), its tunnels run next to these. They do not go through BackPack or the Iran server:

```text
 User ─▶ Iran server :443
               ▲
               ║  BackPack tunnel — the container (Railway / Fly.io) dials OUT to Iran
               ▼
 Container ─▶ 127.0.0.1:<port> ─▶ Xray inbound (made in 3x-ui, or in your Rebecca panel)

 SlipGate (optional, Fly.io), a separate path:
 User (SlipNet) ─▶ app IPv4 :53/udp or :443 ─▶ SlipGate ─▶ Internet
```

---

## Install in 5 steps

> This is the Railway route. On Fly.io follow [Fly.io](#flyio) instead.

1. **Fork** this repository.
2. On the **Iran server**, create the tunnel and copy its **Setup Link**.
3. In **Railway**, deploy your fork.
4. Put the link and a panel password in **Variables**.
5. Create a **domain**, read the logs, and create an inbound in the panel.

The steps below use the default panel, 3x-ui. For a Rebecca node, steps 1–3 and creating the domain are the same; take the rest from [Setting up the Rebecca node](#setting-up-the-rebecca-node).

### 1. Fork the project

At the top of this repository on GitHub, click **Fork**, then **Create fork**. From now on you work with your own fork.

> **Never write a link, password or token into your fork's files.** A fork of a public repository is public. Every secret goes only into **Railway → Variables**.

### 2. Create the tunnel on the Iran server

If BackPack is not installed on the Iran server yet:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/AminMGMT/BackPack/main/install.sh)
```

Then open the menu:

```bash
sudo backpack
```

and follow this path (accept the defaults for everything else):

```text
1. Setup Iran
→ Reverse
→ Transport            start with TCP or TCP Mux
→ Iran IP Or Domain    the address Railway must connect to
→ Tunnel Port          e.g. 3002
→ Forwarded Ports      e.g. 443=127.0.0.1:2002   (see "Port forwarding")
→ Tunnel Name
→ Security Token       generated for you; press Enter
→ How Should The Tunnel Be Tuned?   Turbo
```

The final summary shows a **Setup Link** — a single `backpack://…` line. Copy it **in full**. Then open the tunnel port and each forwarded port in the Iran server's firewall:

```bash
ufw allow 3002/tcp     # the tunnel port (use /udp for UDP tunnels such as KCP)
ufw allow 443/tcp      # the port your users connect to
```

You can get the link again later from `sudo backpack` → `Manage` → `Setup Link`.

**Which transport?** TCP and TCP Mux are a good start; TCP + Stealth, WS/WSS and UDP + KCP + FEC also work on Railway. **PCK** (needs `iptables` and raw socket access) and **Direct** tunnels (Iran has to connect out to the foreign server) do not work on Railway. For help choosing, see [Choosing a transport](https://github.com/AminMGMT/BackPack/blob/main/docs/choosing-a-transport.md).

### 3. Deploy your fork on Railway

1. Sign in at [railway.com](https://railway.com) and choose **New Project → Deploy from GitHub repo**.
2. If your fork is not listed, click **Configure GitHub App** and give Railway access to it.
3. Select your fork (`<your-username>/Backpack-Railway`). Railway finds the `Dockerfile` and builds it; this takes a few minutes.

### 4. Set the variables

Open the service → **Variables** tab → **Raw Editor**, and paste these two lines (with your own values):

```env
TUNNEL_LINK=backpack://PASTE-THE-FULL-LINK-HERE
PANEL_PASSWORD=choose-a-strong-password
```

`TUNNEL_LINK` is the full link from step 2. `PANEL_PASSWORD` is the BackPack panel password (at least 8 characters). Click **Deploy** and the service restarts with the new values.

### 5. Create a domain and check that it works

**Settings → Networking → Generate Domain**; when it asks for the port, enter `7777`. (Every Railway service has one domain with one target port; to see the 3x-ui panel instead, change that number to `2053`.) **Keep Replicas at 1** — two containers using the same token kick each other off the tunnel.

Under **Deployments → View Logs** you should see:

```text
[panel] web panel on port 7777 under /k7Hq2mVx9TnPaw/ (anything outside that path answers 404)
[tunnel-setup] Applying the setup link from TUNNEL_LINK...
[tunnel-setup] Tunnel is up and connected.
```

If the last line is this instead, it is not an error: the tunnel was built and keeps retrying on its own (likely causes are in [Troubleshooting](#troubleshooting)):

```text
[tunnel-setup] Tunnel is running but has not connected yet; supervisord keeps it running and it keeps retrying on its own.
```

Now:

- **BackPack panel:** open `https://<your-railway-domain>/<path>/` and sign in with `PANEL_PASSWORD`. The secret `<path>` is generated for you: look in the log for `[panel] web panel on port ... under /<path>/`. (The address without the path deliberately returns `404`.)
- **3x-ui:** temporarily set the domain's Target Port to `2053` and open `https://<your-railway-domain>/`. The first time, both username and password are `admin`; **change them immediately.** Create an **inbound whose port is exactly the one you put in the Iran server's Forwarded Ports** (`2002` in the example). The tunnel delivers traffic to `127.0.0.1:2002` inside the container, and if nothing listens there the log says `nothing is listening on 127.0.0.1:2002 on THIS server`.
- **Clients:** in the user's client config, use the **Iran server's IP** and the **public port** (e.g. `443`), not the Railway address.

---

## Railway with GitHub Actions

The **Deploy to Railway** workflow does steps 3–5 for you: it finds or creates the project and service, adds the volume on `/etc/x-ui`, sets the variables, creates a domain, then builds and deploys. (SlipGate is not available on Railway.)

1. Create an **account** token at [railway.com/account/tokens](https://railway.com/account/tokens) with **No workspace** selected. A project token is not enough. The token can manage your whole Railway account.
2. In your fork, add the secrets `RAILWAY_API_TOKEN`, `TUNNEL_LINK`, `PANEL_PASSWORD` (and, if you use them, `TEST_LINK`, `REBECCA_NODE_BUNDLE`, `REBECCA_CONTROL_BOOTSTRAP`) under **Settings → Secrets and variables → Actions**.
3. Run **Actions → Deploy to Railway → Run workflow**. Leave the boxes empty the first time. The end of the log shows the address; the panel path is in the Railway deploy logs.

- Defaults: project `backpack-<your GitHub name>`, service `backpack`, domain port `7777`. `domain_port` = `2053` shows 3x-ui instead (change `admin` / `admin` at once).
- An empty box keeps what the service already has. To remove a variable, delete it in Railway and delete the GitHub secret of the same name.
- Already deployed by hand? Give the exact `project_name` and `service_name`, and disconnect the service's GitHub source, or every commit deploys twice.
- `RAILWAY_AUTODEPLOY` = `true` (a repository variable) deploys on every push.
- From your computer: `npm i -g @railway/cli`, export the same names, then `bash railway-deploy.sh`.

Persian guide with every box explained: [RAILWAY_FA.md](RAILWAY_FA.md).

---

## Updating your fork

When this repository changes, open your fork on GitHub and click **Sync fork → Update branch**. By default Railway builds and deploys again on every new commit.

Each build also fetches the latest official BackPack release (the versions of the Rebecca node and its Xray are pinned in the `Dockerfile` and change only when this project changes them).

On Fly.io, after **Sync fork** run the *Deploy to Fly.io* workflow again (or set `FLY_AUTODEPLOY`); see [Fly.io](#flyio).

---

## Variables

Set them in **Railway → Variables**. On Fly.io, `TUNNEL_LINK`, `TEST_LINK`, `PANEL_PASSWORD`, `XRAY_PANEL`, `REBECCA_NODE_BUNDLE`, `REBECCA_NODE_TO_MASTER` and `REBECCA_CONTROL_BOOTSTRAP` are Fly secrets (the GitHub Action and `fly-deploy.sh` set them for you), and `PANEL_PORT` must match `internal_port` in `fly.toml`.

| Variable | Required? | Default | Description |
|---|---|---|---|
| `TUNNEL_LINK` | To build the tunnel | empty | The full Setup Link `backpack://…` (the whole `sudo backpack link apply 'backpack://…'` line printed with it works too). If empty, no tunnel is created. **It contains the tunnel's token; keep it secret.** |
| `TEST_LINK` | No | empty | A Connection Test link `backpack://t.…` (or the whole `sudo backpack link apply 'backpack://t.…'` line). Runs BackPack's Connection Test when the container starts and prints the verdict in the log. See [Testing the connection](#testing-the-connection). Remove it when you are done |
| `PANEL_PASSWORD` | Recommended | random | BackPack panel password, 8–128 characters |
| `PANEL_PORT` | No | `7777` | Port of the BackPack panel. The Railway domain's Target Port (or `internal_port` in `fly.toml`) must match |
| `BACKPACK_WEBUI` | No | `true` | `false` does not start the BackPack web panel (about 25 MB of RAM; nothing listens on `PANEL_PORT`, so point the domain at `2053`). See [Costs](#costs) |
| `BACKPACK_MONITOR` | No | `true` | `false` does not start BackPack's watchdog, alerts and Telegram bot (about 25 MB of RAM). supervisord still restarts a tunnel whose process exits. See [Costs](#costs) |
| `XRAY_PANEL` | No | `sanaei` | What runs next to the tunnel: `sanaei` (the 3x-ui panel; `3x-ui` works too) or `rebecca` (only the Rebecca node; `rebecca-node` works too). Any other value stops the container with an error in the log |
| `REBECCA_NODE_BUNDLE` | In node mode | empty | The **Node install bundle** your Rebecca panel gives for this node, whole: certificate and private key. See [Setting up the Rebecca node](#setting-up-the-rebecca-node). **Keep it secret.** |
| `REBECCA_NODE_PORT` | No | `62050` | Node mode only. The port the node listens on: the one the panel connects to, the one a Railway TCP Proxy must point at, the one the tunnel forwards to. A number from `1` to `65535`; not `62051` (Xray's API, used by the node itself) and not `PANEL_PORT` |
| `REBECCA_NODE_PUBLIC` | No | `false` | Node mode only. `true`: the panel connects to the node's port directly, without the tunnel. See [Connecting directly](#connecting-directly-without-the-tunnel-railway) |
| `REBECCA_NODE_TO_MASTER` | No | `false` | Node mode only, needed only if the panel cannot reach the node at all. `true`: print the node's public certificate in the log. See [Node to master](#node-to-master-the-node-connects-to-the-panel) |
| `REBECCA_CONTROL_BOOTSTRAP` | No | empty | Node mode only. The whole bootstrap file downloaded from your panel: how the node reaches the panel by itself. It may hold a proxy password; keep it secret |

**SlipGate variables** (Fly.io only; see [SlipGate](#slipgate)):

| Variable | Required? | Default | Description |
|---|---|---|---|
| `SLIPGATE` | To turn it on | what the app already has | `yes` or `no` |
| `SLIPGATE_DOMAIN` | Recommended | `example.com` the first time (testing only) | Your domain |
| `SLIPGATE_PASSWORD` | No | generated, kept on the volume | 8–64 characters from `A-Z a-z 0-9 . _ @ -` |
| `SLIPGATE_USER` | No | `user1` | Lowercase letters, digits, `_`, `-`; starts with a letter |
| `SLIPGATE_DISABLE` | No | empty | Tunnels to leave off, e.g. `soar-direct,naive` |
| `SLIPGATE_NAIVE_DOMAIN` | No | the domain | Domain for NaiveProxy |

- An invalid `PANEL_*` value is ignored and the reason is printed in the log.
- The panel path is generated once and saved on the volume, so the address stays the same (without a volume it changes on every start). It is shown in the log at every start. If you leave `PANEL_PASSWORD` unset, a **new password is generated on every deploy or restart** and printed in the log (on Fly.io: `fly logs`), between two `=====` lines.
- Every deploy (and every restart) starts with a fresh container filesystem and rebuilds the tunnel from `TUNNEL_LINK`. If you change something on the Iran server (ports, transport), get a new link from `Manage → Setup Link`, put it in `TUNNEL_LINK` and deploy again (on Fly.io: `fly secrets set TUNNEL_LINK='backpack://...' -a <app>`, which redeploys the machine so the new value takes effect).

### Protocol helpers

For its HTTPS-based transports BackPack's Connection Test needs three helper programs: NaiveProxy and sing-box for **Naive / HTTP2**, and Xray for **XHTTP / TLS** and **REALITY / Vision**. Without them those rows are *Skipped*. This image installs them while it is built, so they are there at every start.

- They are the releases BackPack itself pins, checked against their SHA256 and placed in `/usr/local/lib/backpack/helpers/<tool>/<version>-<arch>/`, the only place BackPack looks. BackPack's own `install.sh` is not run here (it refuses NaiveProxy on Alpine); `helpers.sh` does the same step. NaiveProxy and sing-box are built for glibc, so the image also carries a small glibc runtime (about 3.6 MB).
- The **build fails** if a download fails, a checksum differs, or a helper is missing or does not run, so an image without its helpers is never deployed.
- **To check a deployment:** the end of the build log and the start of the deploy log show `[helpers] OK naive …`, `OK sing-box …` and `OK xray …`. A `[helpers] WARNING … probably pins another version` means a newer BackPack expects other helper versions: update the pins at the top of `helpers.sh`.

---

## Sanaei panel or Rebecca node

One variable picks what the container runs next to the tunnel. Change it and deploy again; the tunnel and the BackPack panel stay the same.

| `XRAY_PANEL` | What runs | Where you manage it |
|---|---|---|
| not set, or `sanaei` | The [3x-ui](https://github.com/MHSanaei/3x-ui) panel | This container, port `2053`. First sign-in is `admin` / `admin`; change it at once |
| `rebecca` | Only [rebecca-node](https://github.com/rebeccapanel/rebecca-node). **No panel runs here** | Your own [Rebecca panel](https://github.com/rebeccapanel/Rebecca) on another server (for example in Iran), through the tunnel |

- **Both keep their data in the same volume** (`/etc/x-ui`; the node uses the folder `rebecca-node` inside it). Switching back and forth deletes nothing, but 3x-ui's inbounds and users are not moved to your Rebecca panel.
- **Add the volume** (see [Persistence](#persistence)).
- On Fly.io the app remembers `XRAY_PANEL`. To go back, deploy with `XRAY_PANEL=sanaei` (deleting the GitHub variable alone does not change the app).

### Setting up the Rebecca node

You need a working Rebecca panel, **v1.11.0 or newer (tested with v1.12.0)** for this version of the node ([update both together](#updating-rebecca-and-the-node)). By default **the panel connects to the node**, here through the same tunnel (the other way round: [Node to master](#node-to-master-the-node-connects-to-the-panel)):

```text
 Rebecca panel (Iran) ─▶ Iran 127.0.0.1:62060 ═ BackPack tunnel ═▶ container 127.0.0.1:62050  rebecca-node
 User                 ─▶ Iran :443            ═ BackPack tunnel ═▶ container 127.0.0.1:2002   Xray inbound
```

**1. Add the node's port to the tunnel (Iran server).** In **Forwarded Ports**, next to your users' ports, add the node's port (on an existing tunnel: `Manage → Edit → Change forwarded ports`):

```text
443=127.0.0.1:2002, 127.0.0.1:62060=127.0.0.1:62050
```

The first `127.0.0.1:` makes port `62060` reachable only from the Iran server itself, not from the internet. `62060` avoids a clash with a node that may already use `62050` on that server; any free port works.

If you changed `REBECCA_NODE_PORT`, use it instead of `62050` on the right of the `=`.

If your **panel is on another server** (or runs in Docker without host networking, so its `127.0.0.1` does not reach the tunnel server): write `62060=127.0.0.1:62050`, open port `62060` in the tunnel server's firewall for the panel's IP only, and in step 2 use the tunnel server's address instead of `127.0.0.1`.

**2. Add the node in your Rebecca panel.** **Nodes → Add Node**:

| Field | Value |
|---|---|
| Address | `127.0.0.1` |
| Control port | `62060` (the port you chose on the Iran server) |

After saving, the panel shows the **Node install bundle**. **Copy all of it** (or use "Download install bundle"). Later you can copy the same text from the node's edit page, under "Certificate". It has two parts and both are needed:

```text
-----BEGIN CERTIFICATE-----
...
-----END CERTIFICATE-----
-----BEGIN RSA PRIVATE KEY-----
...
-----END RSA PRIVATE KEY-----
```

**3. Set the variables** (Railway → **Variables**):

```env
XRAY_PANEL=rebecca
TUNNEL_LINK=backpack://PASTE-THE-FULL-LINK-HERE
PANEL_PASSWORD=choose-a-strong-password
```

Then add one more with **New Variable**: name `REBECCA_NODE_BUNDLE`, and paste **the whole install bundle** as its value. Several lines are fine; it is still read if the lines get joined when pasting.

On **Fly.io**: create a GitHub secret `REBECCA_NODE_BUNDLE` and set the variable `XRAY_PANEL` = `rebecca`, or from your computer (with the file downloaded from the panel):

```bash
export XRAY_PANEL=rebecca REBECCA_NODE_BUNDLE="$(cat node_install_bundle.pem)"
bash fly-deploy.sh        # together with TUNNEL_LINK and PANEL_*, as in the Fly.io section
```

**4. Deploy and check.** The log should show:

```text
[rebecca-node] install bundle taken from REBECCA_NODE_BUNDLE
[rebecca-node] starting rebecca-node 1.10.0 on 127.0.0.1:62050
```

and the node in your panel should turn **Connected** (if it does not after a minute or two, press "Reconnect" and see [Troubleshooting](#troubleshooting)).

**5. Inbounds and users** are made in your panel as usual. Two things must match the tunnel: the **inbound's port** is the container-side port in Forwarded Ports (`2002` in the example), and in the **host** of that inbound **Address** = the Iran server's IP and **Port** = the public port (`443`). Note that inbounds belong to the panel's core config, so every node that uses that config runs them.

### Connecting directly, without the tunnel (Railway)

If you do not want the tunnel for now, the panel can connect straight to the node. The panel's server must be able to reach Railway's TCP Proxy address.

1. In **Variables**, next to `XRAY_PANEL=rebecca` and `REBECCA_NODE_BUNDLE`, add this (`TUNNEL_LINK` is not needed):

```env
REBECCA_NODE_PUBLIC=true
```

2. In Railway: **Settings → Networking → TCP Proxy**, enter the node's port (`62050`, or what `REBECCA_NODE_PORT` is) and redeploy. Railway gives you an address and a port, such as `xxxx.proxy.rlwy.net:11105`: it is shown as `xxxx.proxy.rlwy.net:11105 → :62050`, the first part is what the outside uses and `62050` is the node's port.
3. The log repeats them:

```text
[rebecca-node] starting rebecca-node 1.10.0 on 0.0.0.0:62050
[rebecca-node] In your Rebecca panel give this node the address xxxx.proxy.rlwy.net and the control port 11105.
```

4. In your Rebecca panel set the node's **address** and **control port** to these (`xxxx.proxy.rlwy.net` and `11105`, **not** `62050`), then press reconnect.

A few seconds after the start (with the TCP Proxy set up) the log says whether the node can be reached through the proxy: `OK: the node answers through the Railway TCP Proxy at xxxx.proxy.rlwy.net:11105`, or `NOT REACHABLE …` with the reason and what to check. It tries for about four minutes, from inside the container, so an `OK` proves the path works, while a `NOT REACHABLE` that is the only sign of trouble is not final: if the panel connects, ignore it.

If it does not connect, check from the panel's server that the address is open:

```bash
timeout 5 bash -c '</dev/tcp/xxxx.proxy.rlwy.net/11105' && echo open || echo closed
```

- The node's port is then visible on the internet, but the node only lets in a client holding this node's certificate and key (mutual TLS).
- **This only connects the panel to the node.** Your users must reach the inbound from outside too. On Railway that means an HTTP domain whose target port is the inbound's port, a WebSocket inbound listening on `0.0.0.0`, and port `443` with TLS in the host. This path has not been tested yet.
- These steps are for Railway. On Fly.io a separate TCP service in `fly.toml` is needed, which this repository does not set up.

### Node to master: the node connects to the panel

With panel `v1.11.0` or newer the node can open the management connection itself, so the panel no longer has to reach it. This replaces only the panel's connection to the node: **your users' traffic still needs the tunnel** (or a public route to the inbound).

**On the panel's server** open TCP `62443` for the node. The panel needs a TLS certificate and its address for this: **System → Settings → Nodes** shows whether the listener is ready.

**If the panel already reaches the node** (through the tunnel, for example), nothing changes here: edit the node in the panel, set **Connection direction** to **Node to master**, leave the certificate field empty and save. The node enrols by itself and remembers it in the volume. After it shows Connected you can remove `127.0.0.1:62060=127.0.0.1:62050` from the tunnel's Forwarded Ports (not your users' ports).

**If the panel cannot reach the node at all:**

1. Add the node in the panel and set `REBECCA_NODE_BUNDLE` as above.
2. Add the variable `REBECCA_NODE_TO_MASTER=true`. The deploy log prints the node's public certificate.
3. In the panel, edit the node: **Node to master**, paste that certificate (from `-----BEGIN` to `-----END`) and save.
4. Press **Download node bootstrap** and put the whole file in the variable `REBECCA_CONTROL_BOOTSTRAP`. Deploy.

The log then says `This node is set to connect to your panel itself, at …` and `OK: the panel's listener for nodes answers at …`, or `NOT REACHABLE …` with the reason. Keep the volume: the node's identity is in it. Without the volume the node has a new certificate: in the panel press **Revoke reverse identity** on this node, then do steps 3 and 4 again with the new one.

The panel does not let you change its listener's address, port or trust while a node uses **Node to master**. Set the node back to **Master to node** first (it needs the Forwarded Port again), make the change, then switch it again.

### Updating Rebecca and the node

- **Update the panel to `v1.12.0` (the latest) together with this project** (the Rebecca developers ask for it). **Back up the panel's database first:** the update changes its schema and going back is not supported.
- A deploy of this project brings the new node. A node that is already in your panel keeps its certificate, settings and usage: nothing to add.
- A quick test here showed node `v1.10.0` also works with panel `v1.9.5`; do not rely on it for long.

### Notes on the node

- **Do not turn on `Real client IP` (PROXY protocol) on the tunnel that carries the node's port.** The panel can no longer connect to the node. So with this tunnel Xray does not see users' real IP addresses.
- By default the node listens only on the container's `127.0.0.1` and is reachable only through the tunnel. Without a tunnel, see [Connecting directly](#connecting-directly-without-the-tunnel-railway).
- The bundle is saved in the volume. While the variable is set, its value is what is used. If you generate a new certificate for the node in the panel, update the variable and deploy again.
- **The bundle contains a private key**; treat it like a password.
- If the panel is unreachable, the node keeps working with its last configuration (after a restart too, given the volume).
- The panel reads users' traffic from the node every few seconds. Traffic made during a panel outage is kept and counted later. When the node is stopped or redeployed it saves the usage not yet read, **if the platform gives it time**: on Railway add the variable `RAILWAY_DEPLOYMENT_DRAINING_SECONDS=30` (without it Railway kills the old deployment at once); `fly.toml` here already allows 30 seconds. A crash or a forced kill can still lose the last seconds. All of this needs the volume.
- A node that starts without saved data (no volume, or a new one) does not repeat earlier usage report numbers, so the Rebecca panel counts its traffic.
- Per-user speed and IP limits, and non-Xray protocols (OpenVPN, WireGuard, …), are **not expected to work** inside the container: they need firewall rights and kernel features. These have not been tested.
- The node's **Restart service** button in the panel works: the node runs the `rebecca-node` command of this container, which restarts the node program (a few seconds; the panel reconnects by itself). On a panel with nothing else going on, a second press can be ignored: the panel gives it the number of the one before and the node, which remembers the numbers it has seen, answers from memory without restarting. Make any other change in the panel first, or run `rebecca-node restart` in the container's shell. **Update service** changes nothing: the node is part of the image, and the log says so. To use another version, deploy again (see below). Do **not** use **Reboot host**; it expects a normal server.
- The same command works in the container's shell: `rebecca-node status`, `restart`, `down`, `up`, `version`.
- Versions are pinned: rebecca-node `v1.10.0` and Xray `v26.11.9` (tested with panels `v1.11.0` and `v1.12.0`). To change them, edit the `Dockerfile` and the checksums in `rebecca.sha256`.
- If you once updated the Xray core **from the panel**, that copy is in the volume and is used instead of the image's (the log says so).

---

## Testing the connection

`TEST_LINK` runs BackPack's own **Connection Test** inside the container: it builds a few temporary test tunnels between this container and your Iran server, measures what gets through for several minutes, and prints the verdict in the log. It builds no real tunnel and changes nothing, so you can try it before `TUNNEL_LINK`, or on a host you are not sure about (Railway, Fly.io).

1. On the Iran server run `sudo backpack` and choose **`0) Connection Test`**. **Leave it open**: the link only works while that test runs.
2. Copy the link it shows (it starts with `backpack://t.`). The whole line `sudo backpack link apply 'backpack://t.…'` is fine too.
3. Put it in `TEST_LINK` and deploy. Railway: **Variables**. Fly.io: a GitHub secret named `TEST_LINK` and run the workflow again, or `fly secrets set TEST_LINK='backpack://t.…' -a <app>`.
4. Read the log for lines that start with `[connection-test]` (Fly.io: `fly logs`). The Iran server shows the results of the same test.
5. When you are done, remove `TEST_LINK`: delete the Railway variable, or on Fly.io run `fly secrets unset TEST_LINK -a <app>` (and delete the GitHub secret).

- A Connection Test link is **not** a Setup Link. A test link in `TUNNEL_LINK`, or a Setup Link in `TEST_LINK`, builds nothing and the log says which one belongs where.
- The test runs again at every start of the container. If `TEST_LINK` is still set after the test on the Iran server has ended, the log only says that the test did not complete.
- For a clean measurement, test before the real tunnel exists (leave `TUNNEL_LINK` empty): a tunnel that is already running shares the same connection and can disturb the numbers.
- The test link carries the test's secret: keep it in Variables or secrets like `TUNNEL_LINK`, and not in your fork.
- The rows **Naive / HTTP2**, **XHTTP / TLS** and **REALITY / Vision** need the [protocol helpers](#protocol-helpers) built into the image. If they are still *Skipped*, look for the `[helpers]` lines in the log.

### What each row needs

The image brings everything a container can bring. A few rows also need something that only the host, or the Iran server, can give. The first `[connection-test]` line of the log says what this host grants.

| Row | Needs | From where |
|---|---|---|
| TCP, TCP MUX, Stealth, WS, WSS, WS MUX, WSS MUX, KCP FEC, QUIC, UDP | nothing special | any container |
| Naive / HTTP2, XHTTP / TLS | the helpers (sing-box + NaiveProxy, Xray) | built into this image |
| REALITY / Vision | Xray, and a cover site that works | Xray: this image. The cover is chosen by the **Iran server**: it tries `www.microsoft.com`, `www.bing.com` and `www.apple.com` and skips the row, saying why, if none works from there. Nothing here changes that |
| PCK, Direct PCK, Spoof | raw sockets (`CAP_NET_RAW`) | Docker grants it by default |
| Direct xDi, xDi + FEC, SNI | `NET_ADMIN` and `/dev/net/tun`, plus `ip` and `tc` | `ip` and `tc` (iproute2): this image. The capability and the device: only the host (Docker: `--cap-add NET_ADMIN --device /dev/net/tun`) |
| Direct GRE | the same, plus the kernel's `ip_gre` module | the host's kernel |
| every Direct row | the Iran server must reach this container's address directly (raw packets, any port) | the network in front of the container: behind a proxy or NAT these rows cannot work |

Without `NET_ADMIN` and `/dev/net/tun` the log shows `/dev/net/tun does not exist` or `Operation not permitted` for the Direct xDi, xDi + FEC, SNI and GRE rows, and they come out *Down*. That is the host's limit, not a missing package.

---

## Port forwarding

On the Iran server, **Forwarded Ports** decides which public port goes to which port **inside the container**:

| Entry | Meaning |
|---|---|
| `443=127.0.0.1:2002` | Users connect to Iran:`443`; the tunnel delivers to `127.0.0.1:2002` in the container |
| `443=127.0.0.1:2002, 8443=127.0.0.1:2003` | Several inbounds over one tunnel |
| `443=127.0.0.1:2002\|127.0.0.1:2003` | Two backends, balanced and health-checked |
| `10000-10009` | A range; each port to the same port |

> **A bare `443` does not mean "any port".** It means something must really listen on `127.0.0.1:443` inside the container. If your inbound is on `2002`, write `443=127.0.0.1:2002`.

- An inbound's port must not be `7777` (BackPack panel). With 3x-ui, `2053` (the panel) and `2096` (its subscription server) are taken too; in node mode, the node's port (`62050`, see `REBECCA_NODE_PORT`) and `62051`.
- If an inbound needs **UDP**: on the Iran server turn on `Manage → Edit → Forward UDP` and run `ufw allow <port>/udp`.
- For the **real client IP**: first turn on **Accept Proxy Protocol** in the inbound, then `Manage → Edit → Real client IP` on the Iran server. The reverse order breaks every connection. **Do not turn it on for the tunnel that carries a Rebecca node's port** (see [Notes on the node](#notes-on-the-node)).
- Do not tunnel the admin panel port (2053).

Full reference: [Port mappings](https://github.com/AminMGMT/BackPack/blob/main/docs/port-mappings.md) and [Behind a panel](https://github.com/AminMGMT/BackPack/blob/main/tutorial/behind-a-panel.md).

---

## Persistence

The Railway container's filesystem is rebuilt on every deploy:

| What | After a deploy |
|---|---|
| Tunnel, BackPack panel path and password | Still there; rebuilt from `TUNNEL_LINK` and `PANEL_*` |
| 3x-ui data (inbounds, users, admin password) and the Rebecca node's files (install bundle, last configuration) | **Wiped**, unless you add a Volume |
| Settings made inside the BackPack panel (2FA, Telegram) | Wiped |
| SlipGate's keys and generated password (Fly.io only) | Kept on the volume (`/etc/x-ui/slipgate`); without it they change and the links stop working |

To keep them: right-click the project canvas in Railway → **Volume** (or press `Ctrl+K` and search for Volume), attach it to the service, and set the **Mount Path** to `/etc/x-ui`. Use this path in both modes (the Rebecca node keeps its files in `/etc/x-ui/rebecca-node`). Only that path is recommended; a Volume on `/etc/backpack` has not been tested.

On **Fly.io** it is the same, and worse: the filesystem is also reset every time the machine restarts or is stopped, not only on deploys. The `fly.toml` in this repository mounts a Fly volume named `xui_data` on `/etc/x-ui`, and `fly-deploy.sh` creates it for you (in the region of the machine). Without that volume this data is lost at every restart (3x-ui goes back to `admin` / `admin`). The container warns about a missing volume in its log.

On every platform, `entrypoint.sh` sets the 3x-ui panel port back to `2053` at each start; the rest of what is in the volume (users, inbounds, admin password) is kept.

---

## Costs

How each platform charges for this project, and where you can save. Prices checked on 2026-12-06 ([Railway](https://docs.railway.com/pricing), [Fly.io](https://fly.io/pricing)); check them again before you decide.

| | Railway | Fly.io |
|---|---|---|
| Compute | What the container **really uses**, per second: RAM $10 / GB / month, CPU $20 / vCPU / month. An idle container costs little | The machine's **size**, busy or idle, per second: shared-cpu-1x 256 MB is $2.19 / month in Ashburn, more RAM is $6 / GB / month, and each region has a multiplier (Ashburn 1.0, Amsterdam 1.038, Frankfurt 1.154). So 512 MB is about $3.69 in Ashburn and $4.26 in Frankfurt |
| Traffic out | $0.05 / GB | $0.02 / GB (North America, Europe), $0.04 (Asia Pacific, Oceania, South America), $0.12 (Africa, India). Inbound is free |
| Volume | $0.15 / GB / month | $0.15 / GB / month, billed on the size you create (1 GB here); the first 10 GB of snapshots are free |
| Fixed part | Hobby plan: $5 / month, which includes $5 of usage, so you never pay less than $5 | Free plan: the first $5 of usage each month is free; after that pay as you go, no minimum |
| Builds | Free (so the helpers' extra image size costs nothing) | |

All of this container's traffic is billed as traffic out: what the tunnel sends back towards Iran, and what Xray sends to the internet.

One deployment, measured on Railway over three days (your numbers will differ): the 3x-ui + Xray + BackPack stack used about **430 MB** of RAM (peak 540 MB) and 0.04 vCPU, and sent about 10 GB a day out; a Rebecca node alone used about **125 MB** (peak 200 MB), 0.003 vCPU and under 1 GB in three days. BackPack's web panel and its watchdog hold about 25 MB each when idle.

Where to save:

- **Traffic is usually the biggest line.** The same 100 GB costs $5 on Railway and $2 on Fly.io (North America and Europe rate). For a busy server Fly.io is cheaper; for a quiet one the fixed part decides: Railway's $5 minimum against Fly.io's free $5.
- **Railway: use less memory**, because RAM is what you pay for around the clock. The Rebecca node needs about 300 MB less than the 3x-ui stack (`XRAY_PANEL=rebecca`). `BACKPACK_WEBUI=false` and `BACKPACK_MONITOR=false` turn off BackPack's web panel and its watchdog: about $0.25 a month each, and you lose that panel and the watchdog's "running but not connected" repair, so most people keep them. Keep Replicas at 1 and the Volume at its small default.
- **Fly.io: pick the size.** You pay for the memory you reserve. `FLY_VM_MEMORY=256` (instead of 512) saves about $1.50 a month and is meant for a Rebecca node only; the 3x-ui stack needs 512. It has not been tested on Fly.io: if the machine restarts for lack of memory, go back to 512. Regions near Ashburn or Amsterdam are about 10 % cheaper than Frankfurt for compute, but the distance to your Iran server changes the speed.
- **Fly.io traffic rates are unclear for Iran.** Fly's docs say traffic is billed at the rate of the region it leaves, its pricing page says by destination, and neither lists the Middle East. Look at your first invoice before you move a busy server.
- **SlipGate** adds to this: a dedicated IPv4 (about $2 a month), 512 MB more RAM (about $3 a month) and its users' outbound traffic.

---

## Fly.io and Blitz.cloud

Railway needs nothing special. On other platforms the tunnel can drop because the platform stops the app, or because its rules do not allow this kind of program.

### Fly.io

Fly stops a machine that receives no incoming web traffic, and a first deploy creates **two machines** by default. Both break this project: the tunnel only dials out, so Fly sees an idle app; and two machines with one `TUNNEL_LINK` take the tunnel away from each other, each with its own empty panel database. The `fly.toml` in this repository turns both off (no auto-stop, one machine, 512 MB, a volume on `/etc/x-ui`), and `fly-deploy.sh` does the whole deployment for you.

#### Automatic: GitHub Actions (recommended)

1. **Fork** this repository and enable Actions in your fork (the **Actions** tab, then *I understand my workflows, go ahead and enable them*).
2. Create a Fly.io token that is allowed to create apps. On your computer, with [flyctl](https://fly.io/docs/flyctl/install/) installed and `fly auth login` done:

   ```bash
   fly tokens create org -o personal -x 8760h
   ```

   Copy the **whole** output. The token can manage everything in that Fly organization, so keep it only in this repository's secrets.
3. In your fork open **Settings → Secrets and variables → Actions → New repository secret** and add:

   | Secret | Value |
   |---|---|
   | `FLY_API_TOKEN` | the token from step 2 |
   | `TUNNEL_LINK` | your BackPack Setup Link |
   | `TEST_LINK` | optional: a Connection Test link, see [Testing the connection](#testing-the-connection) |
   | `PANEL_PASSWORD` | a strong password |
   | `REBECCA_NODE_BUNDLE` | Rebecca node only: the whole [node install bundle](#setting-up-the-rebecca-node) |
   | `REBECCA_CONTROL_BOOTSTRAP` | [Node to master](#node-to-master-the-node-connects-to-the-panel) only |
   | `SLIPGATE_PASSWORD` | optional: the [SlipGate](#slipgate) password |

4. Open **Actions → Deploy to Fly.io → Run workflow**. It creates the app (`backpack-<your GitHub name>`) and the volume, sets the secrets, deploys one machine and checks that it stays one. The end of the log shows your addresses.

**All boxes of Run workflow** (empty or `default` means the secret or variable of the same name, else the default):

| Box | What it sets | Default |
|---|---|---|
| `app_name` | Fly app name | `backpack-<GitHub name>` |
| `region` | Region | `fra` |
| `xray_panel` | `sanaei` or `rebecca` | `sanaei` |
| `memory` | 256, 512, 1024, 2048 MB | `512` (with SlipGate: `1024`) |
| `org` | Fly organization | `personal` |
| `backpack_webui` | BackPack web panel | on |
| `backpack_monitor` | Watchdog | on |
| `tunnel_link` | Setup Link | secret |
| `test_link` | Connection Test link | secret |
| `panel_password` | BackPack panel password | secret |
| `panel_port` | BackPack panel port | `7777` |
| `rebecca_node_port` | Node port | `62050` |
| `rebecca_node_to_master` | Print the node certificate in the log | `false` |
| `rebecca_node_bundle` | Node install bundle | secret |
| `rebecca_control_bootstrap` | Bootstrap file | secret |
| `rebecca_node_public` | Panel connects to the node directly (paid dedicated IPv4) | `false` |
| `slipgate` | `yes`, `no` or `default` | what the app has |
| `slipgate_domain` | SlipGate domain | the earlier value |
| `slipgate_password` | SlipGate password | secret, else generated |
| `slipgate_options` | `user=` `disable=` `naive_domain=` | empty |

- Secret values are masked in the log, but repository Secrets are safer. The Actions logs of a public fork are public.
- Give `panel_port` and `rebecca_node_public` on every deploy (or set them as variables).
- Values sent to the app stay there. An empty box does not remove them; use `fly secrets unset <NAME> -a <app>`.
- The secret `TUNNEL_LINK` (or `TEST_LINK`) is needed on every deploy, even if you only change SlipGate.

Optional **variables** (the *Variables* tab of the same page): `FLY_APP_NAME` (the app name; it must be unique on Fly.io), `FLY_REGION` (default `fra`; if the app already exists, the region of its machine is used, and a different value stops the script with an explanation, because a volume only works in its machine's region), `FLY_ORG` (default `personal`), `FLY_VM_MEMORY` (`512` by default; `256` is meant for a Rebecca node only, see [Costs](#costs)), `XRAY_PANEL` (`sanaei` or `rebecca`), and `FLY_AUTODEPLOY` = `true` to redeploy on every push. After **Sync fork**, run the workflow again (or use `FLY_AUTODEPLOY`).

#### From your computer

```bash
export TUNNEL_LINK='backpack://...' PANEL_PASSWORD='choose-a-strong-password'
export FLY_APP_NAME=my-unique-app-name      # lowercase letters, digits, dashes
# for a Rebecca node:  export XRAY_PANEL=rebecca REBECCA_NODE_BUNDLE="$(cat node_install_bundle.pem)"
fly auth login
bash fly-deploy.sh
```

Running it again just redeploys.

#### Afterwards

- The public address `https://<app>.fly.dev/<path>/` shows the BackPack panel.
- The 3x-ui panel is not public. Run `fly proxy 2053:2053 -a <app>` and open `http://localhost:2053/`. To expose it instead, change `internal_port` to `2053` in `fly.toml`, change the first-login `admin` / `admin` at once, and open the BackPack panel with `fly proxy 7777:7777 -a <app>`.
- In node mode nothing listens on `2053`: if you set `internal_port` to `2053` earlier, set it to `7777` to see the BackPack panel (or use `fly proxy 7777:7777 -a <app>`).
- Fly's own **Launch from GitHub** page writes a separate `fly.toml` into a new branch (`flyio-new-files`) that can change the region and the `internal_port`. Do not merge that branch; use the workflow or `fly-deploy.sh`.
- The script checks the machine count for you. If you ever see two machines in `fly machine list`, run `fly scale count 1`.
- If you already have an app with two machines and no volume, the cleanest fix is `fly apps destroy <app>` and then running the workflow again. Nothing is lost that a redeploy would not have wiped anyway.

<details>
<summary>Doing it by hand instead</summary>

Put your own unique app name on the `app` line of `fly.toml`, then:

```bash
fly apps create <your-app-name>                     # the same name as the `app` line in fly.toml
fly volumes create xui_data --size 1 --region fra    # the region in fly.toml
fly secrets set TUNNEL_LINK='backpack://...' PANEL_PASSWORD='choose-a-strong-password'
fly deploy --ha=false
fly machine list                                     # must show exactly ONE machine
```

</details>

### Blitz.cloud

**Do not use blitz.cloud for this.** Its [terms](https://blitz.cloud/terms/) (section 8, updated 16 November 2026) forbid running "a VPN, proxy or tunnel server that forwards internet traffic, such as Xray, V2Ray, sing-box", and an automated check pauses an app that contains such a program, without a person reviewing it first. A paid plan does not change that. If an app keeps going offline there, look for the email blitz.cloud sends when it pauses an app.


---

<a id="slipgate"></a>

## SlipGate (ten tunnels, same app)

[SlipGate](https://github.com/anonvector/slipgate) runs in the **same Fly.io app and machine** as this project, with completely separate connections: it does not go through the BackPack tunnel or the Iran server. Users connect with the **SlipNet** app.

| Tunnel | Domain | Kind |
|---|---|---|
| `dnstt-socks` / `dnstt-ssh` (and NoizDNS) | `t.` / `ts.` | DNS |
| `slipstream-socks` / `slipstream-ssh` | `s.` / `ss.` | DNS |
| `vaydns-socks` / `vaydns-ssh` | `v.` / `vs.` | DNS |
| `soar-direct` / `soar-ssh` | `r.` / `rs.` | DNS |
| `naive-socks` / `naive-ssh` | the domain itself | HTTPS on 443 |

### Requirements

- A Fly.io account with a card, and this project deployed as in [Fly.io](#flyio)
- A domain whose DNS records you control
- Railway is not supported (no public UDP)

### Turning it on

1. **Sync fork → Update branch**
2. **Actions → Deploy to Fly.io → Run workflow**: `slipgate` = `yes`, `slipgate_domain` = your domain
3. The workflow log prints the dedicated IPv4 and the records. Create them (example `mydomain.com`):

| Type | Name | Value |
|---|---|---|
| `A` | `ns` | the dedicated IPv4 |
| `A` | `@` | the dedicated IPv4 |
| `NS` | `t`, `ts`, `s`, `ss`, `v`, `vs`, `r`, `rs` (one record each) | `ns.mydomain.com` |

On Cloudflare the `A` records must be **DNS only**.

4. Run the workflow again and get the links:

```bash
fly logs -a <app>                              # about 30 s after start, after [slipgate] Client configs
fly ssh console -a <app> -C slipgate-links     # all links at once
```

Import the `slipnet://` links into SlipNet. **They contain the password.**

### What changes

- The BackPack panel moves to `https://<app>.fly.dev:8443/<path>/` (443 goes to NaiveProxy).
- Memory becomes 1024 MB (unless you give `memory`) and a dedicated IPv4 is allocated.
- Inbounds must not use the internal ports `8444`, `8081`, `51080` or `5310`–`5317`.

### Turning it off

Run the workflow with `slipgate` = `no`. The panel returns to 443 and the memory to normal. Keys stay on the volume. **The dedicated IPv4 is not released and keeps being billed.** If you do not need it (and have no public Rebecca node):

```bash
fly ips list -a <app>
fly ips allocate-v4 --shared -a <app>    # if no shared IPv4 is listed
fly ips release <dedicated-IPv4> -a <app>
```

### Security notes

- `soar-direct` has no password: anyone with its domain and public key can use it (ports 53, 80, 443 only). Use `disable=soar-direct` if you do not need it.
- SlipGate users cannot reach the panels or other local services of the machine. If the firewall cannot be set up, SlipGate does not start.
- The Fly organization's private network is not blocked, so give links only to people you trust.

Full guide (Persian): [`slipgate/README.md`](slipgate/README.md)

---

## Security

- **3x-ui: change the password right away** (first boot is `admin` / `admin`). The Railway domain is public and gets scanned (on Fly.io only if you published the panel). You can also change the panel's Web Base Path in 3x-ui's settings.
- **Keep `REBECCA_NODE_BUNDLE` secret too** (only in Variables or secrets). It holds the node's private key. If it leaks, generate a new certificate for the node in the panel.
- **`slipnet://` links contain the password** and appear in `fly logs`; do not post the log publicly. If one leaks, set a new `SLIPGATE_PASSWORD` and deploy.
- **Keep `TUNNEL_LINK` (and `TEST_LINK`) only in Railway Variables or in Fly / GitHub secrets** — not in your fork, a chat, an issue or a log. Anyone who has it can connect to your Iran server in your place. If it leaks, change the token on the Iran server and get a new link.
- The BackPack panel **lives under a secret path and everything outside it returns `404`.** The path is generated randomly; set a strong `PANEL_PASSWORD`. Under **Settings → Security** you can also turn on two-factor sign-in.
- After 5 wrong passwords, sign-in is blocked for 10 minutes. Behind a platform proxy (Railway, Fly.io) all visitors can appear to come from one IP address, so a few failed attempts can lock everyone out for a while.
- Do **not** turn on the **HTTPS** option in the BackPack panel's settings; the panel serves plain HTTP and Railway or Fly.io provides the TLS.

---

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| The Railway address returns `404` without a path | Normal for the BackPack panel. Open `https://<domain>/<path>/` (the log shows the path) |
| `502` or "Application failed to respond" | Set the domain's Target Port to `7777` (BackPack panel) or `2053` (3x-ui; nothing is there in node mode); keep the BackPack panel's HTTPS off; check the logs |
| The 3x-ui login page shows instead of the BackPack panel | Target Port is `2053`; set it to `7777` |
| I don't know the panel path or password | The path is in the log at every start (`[panel] web panel on port ... under /<path>/`). Set `PANEL_PASSWORD` in Variables (Railway) or with `fly secrets set` (Fly.io) and deploy again |
| "too many failed attempts" | Sign-in lockout; wait 10 minutes |
| `PANEL_PASSWORD ignored` | The value is invalid; fix its length and characters as in [Variables](#variables) |
| `TUNNEL_LINK is not set` | The variable is empty |
| `TUNNEL_LINK holds a Connection Test link` | `backpack://t.…` is a test link and builds no tunnel. Put it in `TEST_LINK`, and put the Setup Link from `Manage → Setup Link` in `TUNNEL_LINK` |
| `TEST_LINK holds a Setup Link` | The other way round: a Setup Link goes in `TUNNEL_LINK`. `TEST_LINK` needs the link of `sudo backpack` → `0) Connection Test` |
| `The test did not complete` | The test is no longer open on the Iran server, or its link is old or incomplete. Start a new Connection Test there, copy its new link, and look above the message for BackPack's reason (for example that the Iran server's test coordinator never answered: wrong address, or a firewall in between) |
| `link apply failed (exit N)` | The link is incomplete or damaged. Copy the whole `backpack://…`, or get a fresh one from `Manage → Setup Link` |
| `Tunnel is running but has not connected yet` | Iran firewall (tunnel port; `udp` for KCP), the tunnel not running on Iran, the address inside the link, or a filtered route. On the Iran server run `Manage → Status` and `Health Check` |
| `nothing is listening on 127.0.0.1:<port> on THIS server` | The tunnel is fine but there is no inbound. Create an inbound on that port in the panel (node mode: also check that the node is **Connected** in your panel), or change the forwarded ports on the Iran server (`Manage → Edit → Change forwarded ports`) and update `TUNNEL_LINK` |
| The tunnel is connected but clients can't connect | The inbound port is wrong, UDP is needed but off, or the Iran firewall is closed (see [Port forwarding](#port-forwarding)) |
| Inbounds vanished after a deploy | No Volume (see [Persistence](#persistence)). If they vanished right after changing `XRAY_PANEL`: 3x-ui and Rebecca have separate data; switch back to see the others |
| `ERROR: XRAY_PANEL is '…'` and the container keeps restarting | Set `XRAY_PANEL` to `sanaei` or `rebecca`, or remove it |
| `[rebecca-node] NOT STARTED: REBECCA_NODE_BUNDLE is not set` | The variable is empty and no bundle is saved in the volume. Set the [install bundle](#setting-up-the-rebecca-node) and deploy. The tunnel and the BackPack panel work meanwhile |
| `[rebecca-node] NOT STARTED: REBECCA_NODE_PORT …` | The variable is not a number from `1` to `65535`, or it is `62051` or the same as `PANEL_PORT`. Fix or remove it (empty means `62050`) |
| `[rebecca-node] NOT REACHABLE through the Railway TCP Proxy …` | The proxy accepts the connection but nothing answers behind it (`connected, but the connection was closed without a TLS answer`), although the node answers inside the container. Check that the TCP Proxy's port is the node's port, that no `PORT` variable sends it elsewhere, and deploy again after changing the proxy |
| `[rebecca-node] NOTE: the Railway TCP Proxy points at port …` | The TCP Proxy and the node disagree on the port. Make the proxy's port the node's port (or set `REBECCA_NODE_PORT` to the proxy's) and deploy again |
| `[rebecca-node] NOT REACHABLE: the panel's listener for nodes …` | Node to master: open TCP `62443` (or your custom port) in the panel server's firewall, and check the address and certificate in **System → Settings → Nodes** |
| `[rebecca-node] NOTE: REBECCA_CONTROL_BOOTSTRAP is ignored` | The text is not the whole bootstrap file. Download it again from the node's edit page and paste all of it |
| In the panel: `context deadline exceeded` or `Connection reset by peer`, with `REBECCA_NODE_PUBLIC=true` | The address and port in the panel must be the TCP Proxy's **outside** ones (`xxxx.proxy.rlwy.net` and `11105`), not the node's port and not the HTTP domain (`….up.railway.app`, which cannot carry the node's connection). The proxy's port must be the node's port, and you must deploy again after changing it. The log line `give this node the address …` shows the right values |
| `[rebecca-node] NOT STARTED: REBECCA_NODE_BUNDLE cannot be used` | The text is incomplete. Paste both blocks, `CERTIFICATE` and `PRIVATE KEY`, each from its `-----BEGIN` line to its `-----END` line |
| The node shows an error in the Rebecca panel, such as `node gRPC dial failed … context deadline exceeded` | Check in this order: is the tunnel connected? Is the node's port in Forwarded Ports (`127.0.0.1:62060=127.0.0.1:62050`)? Do the node's address and control port in the panel match it? Is `Real client IP` off? Is `REBECCA_NODE_BUNDLE` the latest bundle of this node? Does the container log show `starting rebecca-node`? Then press "Reconnect" |
| Rebecca: users' links show `{SERVER_IP}` or a wrong address | In your panel, set **Address** and **Port** of the host ([step 5](#setting-up-the-rebecca-node)) |
| `Creating new database with admin/admin` in the log after a restart | The 3x-ui database was not on a persistent volume (see [Persistence](#persistence)) |
| `securecookie: the value is not valid` in the 3x-ui log, and you keep getting logged out | The browser holds a login cookie signed by an older 3x-ui database. It happens when the database was lost or two machines are running (Fly.io): make sure there is exactly one machine and the `xui_data` volume, then clear the site's cookies and sign in again |
| `autostopping machine … excess capacity` in `fly logs` | Fly stopped an idle machine: the app was not deployed with this repository's `fly.toml` (`auto_stop_machines` must be `"off"`). Redeploy with the workflow or `fly-deploy.sh` |
| `needs volumes with name 'xui_data'` when deploying | There is no `xui_data` volume in the machine's region: `fly volumes create xui_data --region <region shown by fly machine list> --size 1 -a <app>` |
| Fly.io shows two machines | `fly scale count 1 -a <app>` (the script does this itself) |
| The tunnel keeps dropping and reconnecting | Only one container may use a given `TUNNEL_LINK`; a second one takes the connection from the first. Railway: Replicas = 1; Fly.io: one machine; stop any old deployment still running elsewhere |
| `sysctl` warnings in the tunnel log | Harmless; the container may not change kernel parameters |
| With SlipGate on, `https://<app>.fly.dev/<path>/` does not open | The panel is on port `8443` |
| `[slipgate] ERROR: the firewall could not be set up` | SlipGate is left off on purpose; BackPack works. Report the log in an issue (without links or passwords) |
| SlipGate links are incomplete in the log | `fly ssh console -a <app> -C slipgate-links` |
| A DNS tunnel does not connect | Check the `NS` records and `A ns`, try another resolver in SlipNet, and look at `fly logs` |
| Only NaiveProxy does not connect | The domain's `A` record must point straight at the dedicated IPv4 (no Cloudflare proxy) so the certificate can be issued |
| A tunnel switched off with `disable` does not come back | The value stays on the app: `fly secrets unset SLIPGATE_DISABLE -a <app>` |

---

## Technical details

<details>
<summary>File layout</summary>

| File | Role |
|---|---|
| `Dockerfile` | Three stages: a throw-away Debian stage that supplies a small glibc runtime, a Debian stage for SlipGate (`amd64` only, pinned, SHA256-checked) copied to `/opt/slipgate`, then the 3x-ui image, which installs `supervisor bash curl gawk xz` and the real `ip`, `tc`, `ss` and `ping` (iproute2, iputils: the Connection Test's GRE, xDi and SNI rows call them), downloads the BackPack binary (verified with `SHA256SUMS`), installs BackPack's helpers (through `helpers.sh`; the build fails if one is missing), downloads `rebecca-node` and Xray (pinned, verified with `rebecca.sha256`), and copies the scripts |
| `helpers.sh` | Installs and checks BackPack's helpers (NaiveProxy, sing-box, Xray): the releases BackPack pins, SHA256-checked, into `/usr/local/lib/backpack/helpers/`. `install` and `verify` run during the build (a failure fails the build); `verify` runs again at every start and prints the `[helpers]` lines |
| `entrypoint.sh` | Reads `XRAY_PANEL` and prepares that mode (3x-ui: database and port `2053`, set again at every start), reports the helpers (`helpers.sh verify`, never stops the container), runs `panel-config.sh`, then `exec supervisord` |
| `supervisord.conf` | Programs: `backpack-webui`, `backpack-monitor`, and `tunnel-setup` and `connection-test` (both one-shot); it includes the chosen panel's file |
| `panel-sanaei.conf` / `panel-rebecca.conf` | The program of each mode: `x-ui`, or `rebecca-node` |
| `rebecca-node.py` | Checks `REBECCA_NODE_BUNDLE` and `REBECCA_NODE_PORT`, saves the bundle in the volume (mode `0600`) and runs `rebecca-node` |
| `rebecca-node-cli.sh` | Installed as the command `rebecca-node`, which the panel's "Restart service" and "Update service" buttons make the node run (the real one needs Docker or systemd). `restart`, `up`, `down`, `status`, `version` act on supervisord; `update` and the others say that the node is part of the image |
| `rebecca.sha256` | Checksums of the node and Xray downloads |
| `panel-config.sh` | Writes `/etc/backpack/webui.json` from `PANEL_*` (atomically, mode `0600`) and generates random values when they are missing |
| `apply-link.sh` | Runs `backpack link apply` with `TUNNEL_LINK`. Exit code `4` ("created but not connected yet") counts as success |
| `conn-test.sh` | Runs `backpack link apply` with the Connection Test link from `TEST_LINK` (after checking that it really is one, so a wrong value gets a clear message), first logging what this host grants (raw sockets, `NET_ADMIN`, `/dev/net/tun`), and prefixes the output with `[connection-test]`. Without `TEST_LINK` it only says so |
| `fake_systemctl.sh` | Stand-in for `systemctl` in a container without systemd |
| `fake_journalctl.sh` | Stand-in for `journalctl`; reads logs from `/var/log` so the panel's Logs page works |
| `fly.toml` | Fly.io settings: one machine, no auto-stop, a volume on `/etc/x-ui`. Railway ignores it |
| `fly-deploy.sh` | One-command Fly.io deployment (app, volume, secrets, deploy, one-machine check); run by the workflow or by hand |
| `.github/workflows/fly-deploy.yml` | The *Deploy to Fly.io* GitHub Action; it runs `fly-deploy.sh` |
| `railway-deploy.sh` | One-command Railway deployment (project, service, volume, variables, domain) |
| `.github/workflows/railway-deploy.yml` | The *Deploy to Railway* GitHub Action; see [RAILWAY_FA.md](RAILWAY_FA.md) |
| `.dockerignore` | Keeps the docs and the Fly files out of the image |
| `slipgate/start.sh` | Prepares SlipGate's chroot and firewall, then runs its `entrypoint.sh` |
| `slipgate/entrypoint.sh` | Makes the keys, password, configuration and links, and runs every SlipGate process |
| `slipgate/links.sh` | The `slipgate-links` command |
| `slipgate/panel-slipgate.conf` | The supervisord program; only when `SLIPGATE_DOMAIN` is set |
| `slipgate/README.md` | The full SlipGate guide |

</details>

<details>
<summary>How the fake systemctl works</summary>

BackPack manages its services with `systemctl` and `journalctl`, and the container has no systemd, so supervisord runs everything and these two scripts translate BackPack's commands:

- For each tunnel BackPack writes `/etc/systemd/system/backpack-<name>.service`. On `start`, `restart` or `enable --now`, a supervisord program is generated from that unit's `ExecStart` into `/etc/supervisor/custom.d/<name>.conf` and kept in sync with it.
- `is-active`, `is-enabled` and `show -p MainPID` are answered with `curl` over XML-RPC on `/run/supervisord.sock` (a few milliseconds instead of roughly 100 ms for `supervisorctl`), because the panel and the watchdog ask for the state constantly.
- `backpack-webui` and `backpack-monitor` are static programs: they are only started, stopped or restarted. A restart of the panel is run detached from the panel itself so it cannot be cut off halfway.
- `disable --now` on a tunnel being deleted also removes its program file, so it does not come back on the next boot.
- Logs are size-capped (1 MB per file) and `systemctl` calls are recorded in `/var/log/fake_systemctl.log`.

If you have a shell in the container (`railway ssh`, or `fly ssh console -a <app>` on Fly.io):

```bash
supervisorctl status
tail -n 50 /var/log/backpack-webui.log
tail -n 50 /var/log/backpack-monitor.log
tail -n 50 /var/log/backpack-<name>.log
tail -n 50 /var/log/fake_systemctl.log
```

</details>

<details>
<summary>Running locally with Docker</summary>

```bash
git clone https://github.com/<your-username>/Backpack-Railway.git
cd Backpack-Railway

docker build -t backpack-railway .

# add  -e XRAY_PANEL=rebecca -e REBECCA_NODE_BUNDLE="$(cat node_install_bundle.pem)"  to run a Rebecca node
docker run --rm -it \
  -p 2053:2053 -p 7777:7777 \
  -e TUNNEL_LINK='backpack://...' \
  -e PANEL_PASSWORD='a-strong-password' \
  -v xui-data:/etc/x-ui \
  backpack-railway
```

Then `http://localhost:7777/k7Hq2mVx9TnPaw/` is the BackPack panel and `http://localhost:2053/` is 3x-ui. The image builds for `amd64` and `arm64` (SlipGate is in `amd64` only and runs only on Fly.io).

</details>

<details>
<summary>Limitations</summary>

- **No systemd.** Anything that relies on systemd timers, cron, `ufw` or `iptables` does not work or has no effect inside the container — for example PCK and "restart every N hours" (set that to `0`).
- **The filesystem is ephemeral** (on Fly.io across restarts too). Only what is in Variables / secrets or on a Volume survives.
- **The 3x-ui panel port is fixed at `2053`.**
- **One domain and one Target Port** per service (on Fly.io: one `internal_port` in `fly.toml`), so only one of the two ports (3x-ui or the BackPack panel) is reachable from outside at a time. If your Railway project offers a TCP Proxy, the second port can be exposed as well, but that path has no TLS and is not recommended for an admin panel.
- The BackPack panel was written mainly for the Iran server; here it runs on the foreign side and is useful for watching this tunnel's status and logs.
- A KCP tunnel has connected from Railway to an Iran server, but not every BackPack transport and feature has been tried in this container.

</details>

---

## License and credits

This repository does not redistribute BackPack, 3x-ui, rebecca-node or SlipGate; it fetches them from their official sources at build time.

- **BackPack** is by **Amin Mohammadi (AminMGMT)**, released under the **GNU Affero General Public License v3.0**: <https://github.com/AminMGMT/BackPack>. The licence covers the code only; the name "BackPack" and its logo belong to the author ([TRADEMARK](https://github.com/AminMGMT/BackPack/blob/main/TRADEMARK.md)), and using them here does not make this repository official. Saying that this project is "based on" or "compatible with" BackPack is always allowed. As required by the [NOTICE](https://github.com/AminMGMT/BackPack/blob/main/NOTICE), the following line must stay unchanged (in forks as well):

```text
Based on BackPack by Amin Mohammadi (AminMGMT)
https://github.com/AminMGMT/BackPack
```

- **3x-ui** is by **MHSanaei** under GPL-3.0: <https://github.com/MHSanaei/3x-ui>.
- **rebecca-node**, from the [Rebecca](https://github.com/rebeccapanel/Rebecca) project, AGPL-3.0: <https://github.com/rebeccapanel/rebecca-node>. **Xray-core** by XTLS, MPL-2.0: <https://github.com/XTLS/Xray-core>.
- **SlipGate** is by **anonvector** under AGPL-3.0: <https://github.com/anonvector/slipgate>. It is fetched from its official release at build time.
- **supervisor** and **Alpine Linux** are in the image too, each under its own licence.
- The rest of BackPack's documentation is in the [main repository](https://github.com/AminMGMT/BackPack); every page there also has a Persian summary.
