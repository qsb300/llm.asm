# shared/net - network cards and a minimal IP stack

Polled, no interrupts, static addressing. A kernel calls `nic_init`, `net_init`, then sends and
receives UDP datagrams; the token-log transfer in `tokxfer.asm` is the first user.

```
tokxfer.asm     blob GET / PUT over UDP (stop-and-wait, 1 KiB chunks); host side is tools/tokhost.py
netstack.asm    ARP (answers and a 4-entry cache), ICMP echo replies, UDP send and receive
nic.asm         picks the first card that answers and gives the stack one interface
drivers/        one file per chip family (below)
```

`nic_init(tsc_mhz)` tries the drivers in this order and stops at the first that finds a card:
PCI (`r8169`, `e1000`, `rtl8139`, `virtio_net`), then a USB adapter (`usb_ecm`). `nic_skip_pci` set
non-zero goes straight to USB. The stack talks only to `nic_send` / `nic_recv` / `nic_link` /
`nic_mac`, so it does not know which card it is on.

## Drivers (`drivers/`)

| File | Cards | Verified |
|---|---|---|
| `r8169.asm` | Realtek RTL8168g / 8111g (XID 0x4c0), RTL8168gu (0x509), RTL8168h / 8111h / 8168M (0x541, 0x6c0) | 8168g on real hardware: gigabit link, ARP, ping, UDP, transmit seen on the wire. gu and h use the Linux sequences, never run on a chip |
| `e1000.asm` | Intel 8254x family (QEMU's `-device e1000`), 82574L IDs | QEMU only |
| `rtl8139.asm` | RTL8139 and register-compatible clones (10/100, port I/O) | QEMU only |
| `virtio_net.asm` | virtio-net, legacy (1af4:1000) and modern (1af4:1041) interfaces | QEMU only (both interfaces) |
| `usb_ecm.asm` | USB Ethernet adapters with a CDC-ECM configuration, on an xHCI root port | TP-Link UE300 (2357:0601, RTL8153, SuperSpeed) on real hardware: ARP, 30 of 30 pings, 0% loss |
| `xhci_drivers_net.asm` | the class driver table for a kernel with a USB keyboard / mouse and an adapter | - |

Each driver exports the same four calls (`*_init`, `*_link`, `*_send`, `*_recv`) and a MAC array.
`usb_ecm.asm` is a class driver on `shared/usb/xhci.asm`; Linux keeps those next to the other NICs
(`drivers/net/usb`) and so does this tree.

## What a consumer provides

- `pml4_table`: the kernel's identity-mapped PML4. The drivers that map their registers uncached
  claim a slot each: **3** xhci, **4** e1000, **5** r8169, **6** virtio-net. Keep them free.
- An image below 4 GiB: DMA rings and buffers are in `.bss`.
- Calibrated TSC rate (`tsc_mhz`, 0 = unknown: the delays then use port 0x80 reads).

## Limits

Static IP and netmask 255.255.255.0 (no DHCP); one card; one bound UDP port; one received
datagram queued; no IP fragmentation or options; UDP checksums not generated or checked;
virtio-net and the USB driver cap frames at 1514 bytes; no multicast.

## Testing without hardware

QEMU models the PCI cards (`-device e1000`, `e1000e`, `rtl8139`, `virtio-net-pci`, with
`disable-legacy=on` for the modern interface) and `usb-net` behind `qemu-xhci`. A UDP socket netdev
(`-netdev socket,udp=127.0.0.1:7001,localaddr=127.0.0.1:7002`) lets a script send raw Ethernet
frames and check the replies, which is how ARP, ICMP and bulk transfers were checked. There is no
QEMU model of the RTL8168 or of the Intel I2xx parts.
