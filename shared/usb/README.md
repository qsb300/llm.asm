# shared/usb - xHCI host controller and USB class drivers

```
xhci.asm                controller bring-up, rings, events, commands, enumeration, endpoints, transfers
xhci.inc                what a class driver sees (device state, endpoint table, the API)
usb2ps2.asm             HID boot-protocol keyboard and mouse, presented as PS/2 bytes
xhci_drivers_hid.asm    the class driver table for a kernel with keyboard and mouse only
```

USB Ethernet adapters are class drivers too but live with the other network drivers:
`shared/net/drivers/usb_ecm.asm`, with its own table `xhci_drivers_net.asm`.

## Flow

`xhci_start` finds every xHCI controller (PCI class 0C/03/30), takes it over from the firmware,
resets it, powers and resets the ports, addresses each device and reads its descriptors, then offers
the device to each driver in the `xhci_drivers` table the consumer links in:

```
xhci_drivers:  dq probe, start      ; one pair per driver, 16 bytes each
               dq 0, 0              ; end
```

`probe(dev)` returns 0 (claimed), 1 (not mine) or -1 (mine, but set-up failed). A driver sets up
its endpoints with `xhci_configure`, sets the transfer callback `[dev + D_CB]`, moves data with
`xhci_ctrl` and `xhci_submit`, and is called back from `xhci_poll` when a transfer completes.
`start(dev)` runs for each claimed device once every port is enumerated, to queue the first
transfers. `xhci.inc` has the details. The USB keyboard path is `usb2ps2_init` -> `xhci_start`;
`xhci_start` does its work only on the first call, so a second driver's init can call it too.

## What it handles

Control, interrupt and bulk endpoints, IN and OUT, up to 4 endpoints per device, up to 4 devices on
each of 2 controllers; SuperSpeed, high, full and low speed devices on root ports; stall recovery on
endpoint 0 and on transfer errors (Reset Endpoint, Set TR Dequeue Pointer); the BIOS ownership
hand-off; BARs above 4 GiB through an uncached window at PML4 slot 3.

Not handled: hubs (a device must be on a root port), hotplug (devices present at boot only), EHCI /
OHCI / UHCI controllers, streams, isochronous endpoints, interrupts (everything is polled).

## Diagnostics

`xhci_seen` / `xhci_nseen` list every device the controller enumerated (vendor and product ID,
class, speed, and whether a driver claimed it); `xhci_stat` counts transfer events and events for an
endpoint nobody owns. A kernel without a serial console can print them: it is how a USB adapter that
enumerated but passed no traffic was debugged.

## Verified

Keyboard and mouse: QEMU under SeaBIOS and OVMF (identical output before and after the controller /
HID split) and a real keyboard on two machines before the split; after the split a real keyboard is
claimed on hardware. USB Ethernet: see `shared/net/README.md`.
