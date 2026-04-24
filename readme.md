# Xray VLESS + REALITY Installer

Minimal installer for `Xray + VLESS + REALITY` on a fresh Linux VPS.

This project does not install any panel. It only installs Xray, generates a REALITY key pair, writes a working server config, and prints a client import link.

## Requirements

- Ubuntu 22.04+ or Debian 12+ recommended
- Root access
- A public VPS
- Cloud firewall or security group must allow `TCP 443`

## Quick Start

Run this on the VPS as `root`:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/pzqjy2010/vless-reality/main/install-vless-reality.sh)
