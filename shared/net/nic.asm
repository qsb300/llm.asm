; ============================================================================
; nic.asm - pick whichever supported NIC is present and expose one interface
;
; Tries r8169.asm (RTL8168 family), e1000.asm (Intel 8254x / 82574L), then
; rtl8139.asm (RTL8139 and clones), then virtio_net.asm (KVM/QEMU/cloud), then a USB adapter (drivers/usb_ecm.asm). netstack.asm talks to this layer,
; so it runs unchanged on either card.
;
;   int nic_init(uint32 tsc_mhz /*edi*/)  eax = 1 r8169, 2 e1000, 3 rtl8139, 4 virtio-net, 5 USB (CDC-ECM), -1 none
;   int nic_link(void)                    1 = link up
;   int nic_send(void *frame, uint32 len)  as e1000_send / r8169_send
;   int nic_recv(void *buf, uint32 max)    as e1000_recv / r8169_recv
;   nic_mac                               6 bytes, valid after nic_init
;   nic_type                              dword, same value nic_init returned
;   nic_skip_pci                          dword: set non-zero before nic_init to skip the PCI cards
; ============================================================================
global nic_init
global nic_link
global nic_send
global nic_recv
global nic_mac
global nic_type
global nic_skip_pci
extern r8169_init, r8169_link, r8169_send, r8169_recv, r8169_mac
extern e1000_init, e1000_link, e1000_send, e1000_recv, e1000_mac
extern rtl8139_init, rtl8139_link, rtl8139_send, rtl8139_recv, rtl8139_mac
extern vnet_init, vnet_link, vnet_send, vnet_recv, vnet_mac
extern usbnic_init, usbnic_link, usbnic_send, usbnic_recv, usbnic_mac

section .text
nic_init:
    push    rbx
    mov     ebx, edi
    mov     dword [rel nic_type], -1
    cmp     dword [rel nic_skip_pci], 0 ; set by the consumer to go straight to a USB adapter
    jne     .u
    call    r8169_init
    test    eax, eax
    jnz     .e
    mov     dword [rel nic_type], 1
    lea     rsi, [rel r8169_mac]
    jmp     .mac
.e: mov     edi, ebx
    call    e1000_init
    test    eax, eax
    jnz     .t
    mov     dword [rel nic_type], 2
    lea     rsi, [rel e1000_mac]
    jmp     .mac
.t: mov     edi, ebx
    call    rtl8139_init
    test    eax, eax
    jnz     .v
    mov     dword [rel nic_type], 3
    lea     rsi, [rel rtl8139_mac]
    jmp     .mac
.v: mov     edi, ebx
    call    vnet_init
    test    eax, eax
    jnz     .u
    mov     dword [rel nic_type], 4
    lea     rsi, [rel vnet_mac]
    jmp     .mac
.u: mov     edi, ebx                    ; last: a USB adapter takes over a second to enumerate
    call    usbnic_init
    test    eax, eax
    jnz     .none
    mov     dword [rel nic_type], 5
    lea     rsi, [rel usbnic_mac]
.mac:
    lea     rdi, [rel nic_mac]
    mov     ecx, 6
    cld
    rep     movsb
.none:
    mov     eax, [rel nic_type]
    pop     rbx
    ret

nic_link:
    cmp     dword [rel nic_type], 1
    je      r8169_link
    cmp     dword [rel nic_type], 2
    je      e1000_link
    cmp     dword [rel nic_type], 3
    je      rtl8139_link
    cmp     dword [rel nic_type], 4
    je      vnet_link
    cmp     dword [rel nic_type], 5
    je      usbnic_link
    xor     eax, eax
    ret

nic_send:
    cmp     dword [rel nic_type], 1
    je      r8169_send
    cmp     dword [rel nic_type], 2
    je      e1000_send
    cmp     dword [rel nic_type], 3
    je      rtl8139_send
    cmp     dword [rel nic_type], 4
    je      vnet_send
    cmp     dword [rel nic_type], 5
    je      usbnic_send
    mov     eax, -1
    ret

nic_recv:
    cmp     dword [rel nic_type], 1
    je      r8169_recv
    cmp     dword [rel nic_type], 2
    je      e1000_recv
    cmp     dword [rel nic_type], 3
    je      rtl8139_recv
    cmp     dword [rel nic_type], 4
    je      vnet_recv
    cmp     dword [rel nic_type], 5
    je      usbnic_recv
    xor     eax, eax
    ret

section .bss
nic_mac:        resb 8
nic_type:       resd 1
nic_skip_pci:   resd 1
