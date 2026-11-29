#!/usr/bin/env bash
# A Windows VM on the same libvirt host as the lab, for desktop work. NOT part of the cluster:
# Terraform, Ansible, Argo CD and reset-lab.sh never touch it. Guide: docs/windows-vm.md
#
#   WIN_ISO=/path/to/your-windows.iso bash scripts/windows-vm.sh create
#   bash scripts/windows-vm.sh view | start | stop | status | eject | delete
#
# Settings (env vars, all optional except WIN_ISO for create):
#   WIN_ISO   path to YOUR Windows ISO (never committed; download it yourself from microsoft.com)
#   VM_NAME   default win10      VM_RAM_MB default 6144      VM_CPUS default 4      VM_DISK_GB default 64
#   VM_OS     default win10 (use win11 for Windows 11: also adds UEFI + a virtual TPM)
set -euo pipefail
VM_NAME="${VM_NAME:-win10}"; VM_RAM_MB="${VM_RAM_MB:-6144}"; VM_CPUS="${VM_CPUS:-4}"
VM_DISK_GB="${VM_DISK_GB:-64}"; VM_OS="${VM_OS:-win10}"
WIN_ISO="${WIN_ISO:-/var/lib/libvirt/images/<your-windows>.iso}"   # placeholder: set WIN_ISO
V="sudo virsh --connect qemu:///system"

need_iso() {
  if [[ "$WIN_ISO" == *"<your-windows>"* ]]; then
    echo "Set WIN_ISO to your Windows ISO, e.g.  WIN_ISO=~/Downloads/Win10_22H2_English_x64v1.iso bash $0 create"; exit 1; fi
  [ -f "$WIN_ISO" ] || { echo "ISO not found: $WIN_ISO"; exit 1; }
  # libvirt runs the VM as 'libvirt-qemu', which usually can't read files under your home folder.
  if ! sudo -u libvirt-qemu test -r "$WIN_ISO" 2>/dev/null; then
    echo "libvirt can't read $WIN_ISO (Permission denied). Either:"
    echo "  a) keep it where it is and let libvirt pass through the folders above it:"
    d="$(dirname "$(readlink -f "$WIN_ISO")")"; dirs=""
    while [ "$d" != "/" ]; do dirs="$d $dirs"; d="$(dirname "$d")"; done
    echo "     sudo setfacl -m u:libvirt-qemu:x $dirs && sudo setfacl -m u:libvirt-qemu:r $(readlink -f "$WIN_ISO")"
    echo "  b) or put it in libvirt's folder:  sudo mv \"$WIN_ISO\" /var/lib/libvirt/images/  (then point WIN_ISO there)"
    exit 1
  fi
}
viewer() { virt-viewer --connect qemu:///system "$VM_NAME" >/dev/null 2>&1 & echo "Viewer opening for $VM_NAME (or use Virtual Machine Manager)"; }

case "${1:-status}" in
  create)
    need_iso
    $V dominfo "$VM_NAME" >/dev/null 2>&1 && { echo "$VM_NAME already exists. 'delete' it first or set VM_NAME."; exit 1; }
    free_mb=$(awk '/MemAvailable/ {print int($2/1024)}' /proc/meminfo)
    [ "$free_mb" -lt "$VM_RAM_MB" ] && echo "Note: only ${free_mb} MB free. Stop the cluster first: bash scripts/lab.sh stop"
    extra=()
    [ "$VM_OS" = "win11" ] && extra=(--boot uefi --tpm backend.type=emulator,backend.version=2.0,model=tpm-crb)
    sudo virt-install --connect qemu:///system --name "$VM_NAME" \
      --memory "$VM_RAM_MB" --vcpus "$VM_CPUS" --cpu host-passthrough --os-variant "$VM_OS" \
      --disk size="$VM_DISK_GB",bus=sata,format=qcow2 --cdrom "$WIN_ISO" \
      --network network=default,model=e1000e --graphics spice --video qxl --noautoconsole "${extra[@]}"
    viewer
    echo "Click into the window and press a key at 'Press any key to boot from CD'."
    echo "Setup: 'I don't have a product key' -> Pro -> Custom -> blank drive. Sign-in: Offline account."
    ;;
  view)   viewer ;;
  start)  $V start "$VM_NAME"; viewer ;;
  stop)   $V shutdown "$VM_NAME" ;;
  status) $V list --all; $V domifaddr "$VM_NAME" 2>/dev/null || true ;;
  eject)  # after Windows is installed: remove the ISO from the virtual CD drive
    dev=$($V domblklist "$VM_NAME" --details | awk '$2=="cdrom"{print $3; exit}')
    [ -n "$dev" ] && $V change-media "$VM_NAME" "$dev" --eject --config && echo "ISO ejected" || echo "no CD drive found" ;;
  delete)
    read -rp "Delete VM $VM_NAME and its disk for good? Type the name to confirm: " ans
    [ "$ans" = "$VM_NAME" ] || { echo "Cancelled"; exit 1; }
    # delete only the VM's own hard disk(s); --remove-all-storage would also delete an ISO sitting in a libvirt pool
    disks=$($V domblklist "$VM_NAME" --details | awk '$2=="disk"{print $4}' | paste -sd, -)
    $V destroy "$VM_NAME" 2>/dev/null || true
    $V undefine "$VM_NAME" --nvram --storage "$disks" 2>/dev/null || $V undefine "$VM_NAME" --storage "$disks"
    echo "Deleted $VM_NAME and $disks. Your ISO was not touched." ;;
  *) echo "usage: [WIN_ISO=...] $0 create|view|start|stop|status|eject|delete"; exit 1 ;;
esac
