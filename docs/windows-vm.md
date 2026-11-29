# Windows VM on the lab host (side tool, not part of the lab)

A Windows desktop in a VM on the same KVM/libvirt host as cp1, w1 and w2, for work that needs Windows.
It is **not** part of the GitOps lab: Terraform, Ansible, Argo CD and `scripts/reset-lab.sh` never touch it,
and nothing about it is in the cluster. The Windows ISO is **never** stored in this repo.

## Before you start

| Need | Why |
| --- | --- |
| A Windows ISO you downloaded yourself (microsoft.com/software-download) | Licensed media: it stays on your disk, never in Git |
| About 6 GB free RAM | The cluster uses 11 of 18 GB, so stop it first: `bash scripts/lab.sh stop` |
| `virt-viewer` and `virt-manager` | `sudo apt install -y virt-viewer virt-manager` (Windows 11 also needs `swtpm swtpm-tools ovmf`) |

## Create it

```bash
WIN_ISO=/path/to/your-windows.iso bash scripts/windows-vm.sh create        # Windows 10 (default)
WIN_ISO=/path/to/your-windows.iso VM_OS=win11 VM_NAME=win11 bash scripts/windows-vm.sh create   # Windows 11
```

Defaults: 6 GB RAM, 4 CPUs, 64 GB disk, SATA disk and e1000e network card (Windows sees both without extra drivers).
Change them with `VM_RAM_MB`, `VM_CPUS`, `VM_DISK_GB`.

In the installer: press a key at "Press any key to boot from CD" → **I don't have a product key** → **Pro** →
**Custom** → the blank drive. At sign-in choose **Offline account → Limited experience** for a local account.
It runs unactivated (watermark) until you add a key.

## Day to day

| Command | What it does |
| --- | --- |
| `bash scripts/windows-vm.sh view` | open the window |
| `bash scripts/windows-vm.sh start` / `stop` | power on (and open) / shut down cleanly |
| `bash scripts/windows-vm.sh status` | all VMs, plus the Windows VM's IP |
| `bash scripts/windows-vm.sh eject` | remove the ISO from the virtual CD after installing |
| `bash scripts/windows-vm.sh delete` | delete the VM and its disk (asks you to type the name; the ISO is kept) |

Then bring the cluster back: `bash scripts/lab.sh start`.

## Problems we hit (Nov 29, 2026)

| Message | Why | Fix |
| --- | --- | --- |
| `Could not open '…/Downloads/….iso': Permission denied` | libvirt runs the VM as `libvirt-qemu`, which can't enter your home folder | The script stops and prints the exact `setfacl` command, or move the ISO to `/var/lib/libvirt/images/` |
| Viewer says "Waiting for guest domain to start" | `virt-viewer` without `--connect qemu:///system` looks at your user's (empty) libvirt, not the system one | Use `scripts/windows-vm.sh view`, or Virtual Machine Manager |

## Network

It gets an address from the lab network's DHCP range (192.168.122.100–199), so it never clashes with the nodes
(.10–.12) or MetalLB (.240–.250). It can reach the lab sites if you add their names to `C:\Windows\System32\drivers\etc\hosts`.
