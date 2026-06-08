<div align="center">

# 🔒 Palo Alto → Azure Site-to-Site VPN via BGP

### Dual-ISP Active/Standby with Advanced Routing Engine (ARE)

[![PAN-OS](https://img.shields.io/badge/PAN--OS-10.2%2B-orange?style=flat-square&logo=paloaltonetworks)](https://docs.paloaltonetworks.com)
[![Azure](https://img.shields.io/badge/Azure-VpnGw2%2B-blue?style=flat-square&logo=microsoftazure)](https://learn.microsoft.com/azure/vpn-gateway)
[![BGP](https://img.shields.io/badge/Routing-BGP%20%2B%20APIPA-green?style=flat-square)](https://en.wikipedia.org/wiki/Border_Gateway_Protocol)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow?style=flat-square)](LICENSE)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen?style=flat-square)](CONTRIBUTING.md)

**A production-ready, step-by-step runbook for deploying IPsec + BGP between Palo Alto Networks firewall and Microsoft Azure — with automatic dual-ISP failover. No static routes. No manual intervention.**

[📖 Full Runbook](runbook.md) · [⚙️ CLI Reference](configs/cli-reference.sh) · [🐛 Report Issue](.github/ISSUE_TEMPLATE/feedback.md) · [🤝 Contribute](CONTRIBUTING.md)

</div>

---

## 📐 Architecture

![Architecture Diagram](images/diagram-architecture.png)

**How it works:**
- **ISP-Primary** carries all traffic — BGP Local-Preference 200 inbound; clean advertisement outbound
- **ISP-Secondary** is always-on standby — BGP Local-Preference 100 inbound; AS-path prepend outbound (so Azure also prefers Primary)
- Both tunnels stay **UP simultaneously** — failover is automatic within BGP hold-time (~30–90s, tunable)

---

## ⚡ Quick Reference

| Parameter | ISP-Primary | ISP-Secondary |
|-----------|-------------|---------------|
| On-prem Public IP | `198.51.100.10` | `198.51.100.20` |
| Azure VNG Public IP | `203.0.113.10` | `203.0.113.11` |
| APIPA – Azure side | `169.254.21.1` | `169.254.22.1` |
| APIPA – On-prem side | `169.254.21.2` | `169.254.22.2` |
| On-prem ASN | `65001` | `65001` |
| Azure ASN | `65515` | `65515` |
| On-prem LAN | `10.10.0.0/16` | `10.10.0.0/16` |
| Azure VNet | `10.100.0.0/16` | `10.100.0.0/16` |
| Tunnel Priority | **Primary** (LP 200) | Standby (LP 100 + prepend) |

> **Note:** All IPs use RFC 5737 documentation ranges. Replace with your actual values.

---

## 🗂️ Repo Structure

```
paloalto-azure-bgp-runbook/
├── README.md                   ← You are here (overview + quick ref)
├── runbook.md                  ← Full step-by-step deployment guide
├── images/
│   ├── diagram-architecture.png   ← Network topology diagram
│   └── diagram-bgp-policy.png     ← BGP inbound/outbound policy flow
├── configs/
│   └── cli-reference.sh           ← All Palo Alto CLI verification commands
├── CONTRIBUTING.md             ← How to contribute improvements
├── LICENSE                     ← MIT License
└── .github/
    └── ISSUE_TEMPLATE/
        └── feedback.md         ← Issue template for corrections/additions
```

---

## ✅ Prerequisites Checklist

### Azure
- [ ] Azure subscription with Contributor access
- [ ] VNet created (e.g., `10.100.0.0/16`)
- [ ] `GatewaySubnet` created (minimum `/27`)
- [ ] VPN Gateway SKU: **VpnGw2 or higher**

### Palo Alto
- [ ] PAN-OS **10.2+** with Advanced Routing Engine (ARE)
- [ ] Two internet-facing interfaces (one per ISP)
- [ ] IKE + IPsec Crypto Profiles defined (IKEv2 recommended)
- [ ] Tunnel interfaces created: `tunnel.1`, `tunnel.2`

### Network
- [ ] Pre-shared keys prepared (unique per tunnel)
- [ ] UDP 500/4500 permitted from both ISP IPs to Azure VNG
- [ ] TCP 179 (BGP) allowed between APIPA peers inside tunnels

---

## 🚀 Deployment Overview

```
Step 1 ─── Azure: Create Virtual Network Gateway (Active-Active, ASN 65515)
Step 2 ─── Azure: Create Local Network Gateways (one per ISP)
Step 3 ─── Azure: Create VPN Connections (BGP enabled)
Step 4 ─── Palo Alto: Configure IKE Gateways
Step 5 ─── Palo Alto: Configure IPsec Tunnels
Step 6 ─── Palo Alto: Assign APIPA IPs to tunnel interfaces
Step 7 ─── Palo Alto: BGP General (ASN 65001, Install Route, Enforce First AS)
Step 8 ─── Palo Alto: Advertise local network (10.10.0.0/16)
Step 9 ─── Palo Alto: Create Prefix Lists (PL-AZURE-IN, PL-LOCAL-OUT)
Step 10 ── Palo Alto: Create Route Maps (LP + AS-prepend)
Step 11 ── Palo Alto: Create BGP Filtering Profiles
Step 12 ── Palo Alto: Create Peer Groups
Step 13 ── Palo Alto: Create BGP Peers
Step 14 ── Verify: CLI + Azure Portal BGP peer status
```

**→ [Full step-by-step instructions in runbook.md](runbook.md)**

---

## 🔁 BGP Policy Flow

![BGP Policy Diagram](images/diagram-bgp-policy.png)

---

## 🔍 Quick Verification

```bash
# Check both BGP peers are Established
> show advanced-routing bgp peer status

# Confirm Azure route is in RIB via ISP-Primary (LP 200)
> show advanced-routing bgp loc-rib-detail

# Confirm AS-prepend is applied on outbound to ISP-Secondary
> show advanced-routing bgp peer advertised-routes peer Peer-Azure-ISP-Secondary

# IPsec tunnel health
> show vpn ike-sa
> show vpn ipsec-sa
```

See [configs/cli-reference.sh](configs/cli-reference.sh) for all commands with descriptions.

---

## 🔄 Failover Behaviour

| Event | Result |
|-------|--------|
| ISP-Primary drops | DPD detects → BGP withdraws LP-200 routes → ISP-Secondary (LP 100) takes over automatically |
| ISP-Primary recovers | BGP re-establishes → LP-200 routes reinstalled → traffic reverts |
| ISP-Secondary drops | No impact — ISP-Primary continues unaffected |
| Both drop | All Azure routing lost — restores when either tunnel recovers |

> **Pro tip:** Reduce BGP Keepalive to `10s` / Hold-Time to `30s` and enable **BFD** for sub-second failover detection (PAN-OS 10.2+).

---

## 🛠️ Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| BGP stays Idle/Active | PSK mismatch or IKE Phase 1 failure | Verify PSK; check IKE proposals match on both sides |
| BGP up but no routes | Prefix list blocking routes | Review `PL-AZURE-IN`; verify network statement |
| Only one tunnel active | APIPA peer IP mismatch on LNG | Confirm APIPA IPs match tunnel interface IPs |
| Asymmetric routing | LP or AS-prepend misconfigured | Re-check route maps; confirm LP=200 on Primary |
| Azure shows peers down | Active-Active not enabled | Verify Active-Active + both VNG public IPs |
| Route missing from RIB | Install Route not checked | Enable in BGP General settings |

---

## 📚 Related Resources

- [Palo Alto Advanced Routing Engine Docs](https://docs.paloaltonetworks.com/pan-os/10-2/pan-os-networking-admin/advanced-routing)
- [Azure VPN Gateway BGP Overview](https://learn.microsoft.com/en-us/azure/vpn-gateway/vpn-gateway-bgp-overview)
- [Azure Active-Active VPN Gateway](https://learn.microsoft.com/en-us/azure/vpn-gateway/vpn-gateway-highlyavailable)
- [BGP APIPA for Azure VPN](https://learn.microsoft.com/en-us/azure/vpn-gateway/bgp-howto)
- [RFC 5737 – Documentation IP Ranges](https://datatracker.ietf.org/doc/html/rfc5737)

---

## 🤝 Contributing

Found an error, have a better approach, or want to add a new scenario (e.g., ECMP, BFD config, Azure Route Server)? See [CONTRIBUTING.md](CONTRIBUTING.md) — PRs are welcome.

---

## 📄 License

This project is licensed under the [MIT License](LICENSE). Use it, share it, adapt it.

---

<div align="center">
<sub>Built for the community — no client data, no proprietary info. All IPs are RFC 5737 documentation ranges.</sub>
</div>
