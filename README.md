## arr-stack
Simplify your ARR stack deployment on Proxmox VE.

arr-stack creates a single Proxmox LXC container and installs multiple *arr applications into that container using the Community Scripts project.

----

## Acknowledgements

This project builds on the excellent Community Scripts project for Proxmox VE.

Community Scripts:
https://github.com/community-scripts/ProxmoxVE

---

## What is this?

**Simplify your arr-stack setup with community-driven automation scripts.**

Install and configure a single LXC container that hosts your favourite *arr applications.. Paste the command into your Proxmox shell, answer a few prompts, and your container is up and running.

---

## Requirements

| Component      | Details                                          |
| -------------- | ------------------------------------------------ |
| **Proxmox VE** | Version 8.4, 9.0, 9.1, or 9.2                    |
| **Host OS**    | Proxmox VE (Debian-based)                        |
| **Access**     | Root shell access on the Proxmox host            |
| **Network**    | Internet connection required during installation |

---

## Getting Started

The fastest way to find and run scripts:

1. Open the **Proxmox Shell**.
2. Paste the installation command. 

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/arrbuilder/arr-stack/main/arr-stack.sh)"
```

3. Choose **Default** or **Advanced** setup.
4. Follow the prompts.
5. Done.

The script page documents what the container includes, default resource allocation, and post-install notes.

---

## How the Scripts Works

The script follows the same pattern as the community scripts:

**Default mode** — Picks sensible resource defaults (CPU, RAM, storage) and asks only the minimum required questions. Most installs finish in under five minutes.

**Advanced mode** — Gives you full control over container settings, networking, storage backends, and application-level configuration before anything is installed.

After installation, the container includes a **post-install helper** accessible from the Proxmox shell. It handles common tasks like:

- Applying updates to the installed service
- Changing application settings without manually editing config files
- Basic troubleshooting and log access

---

## License

This project is licensed under the [MIT License](LICENSE) — free to use, modify, and redistribute for personal and commercial purposes.

See the full license text in [LICENSE](LICENSE).

---
