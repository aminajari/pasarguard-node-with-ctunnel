# pg-ctunnel

One installer for [PasarGuard Node](https://github.com/PasarGuard/node) and [C-Tunnel](https://github.com/CIAUB/C-Tunnel).
It runs each project's official installer. It is not affiliated with either project.

نصب یک‌جای PasarGuard Node و C-Tunnel با استفاده از نصب‌کننده‌ی رسمی هر پروژه.

## Usage

Requires Linux with systemd and root access. Replace `USERNAME` with your GitHub username.

```bash
curl -fsSLO https://raw.githubusercontent.com/aminajari/pg-ctunnel/main/pg-ctunnel.sh
```

1. Iran server (C-Tunnel only). Choose `Setup Iran` and copy the setup link:

```bash
sudo bash pg-ctunnel.sh iran
```

2. Kharej server (C-Tunnel + PasarGuard Node):

```bash
sudo bash pg-ctunnel.sh kharej 'ctunnel://...'
```

## TLS certificate (optional)

Point your domain to the server users connect to, then run on the Kharej server:

```bash
sudo bash pg-ctunnel.sh cert example.com
```

Port 80 on the domain must reach the Kharej server. If the domain points to the Iran server, forward port 80 through C-Tunnel.

## Notes

- Forward your inbound ports through C-Tunnel.
- Keep setup links, API keys and private keys secret.
- Third-party installers run as root. Review them before use.
- Not yet tested on real servers.
