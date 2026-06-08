# Palo Alto to Azure Site-to-Site VPN via BGP — Complete Runbook (Dual-ISP Active/Standby)

> **TL;DR:** Step-by-step guide to connect a Palo Alto firewall to Microsoft Azure using IPsec + BGP with dual-ISP failover and Advanced Routing Engine (ARE). No static routes needed — all routing is policy-driven.

---

## Who This Is For

- Network engineers deploying SD-WAN or hybrid cloud connectivity
- Anyone setting up Azure VPN Gateway with BGP from a Palo Alto firewall
- Engineers who want automatic failover between two ISPs without BGP flapping issues

**PAN-OS:** 10.2+ (Advanced Routing Engine required)  
**Azure SKU:** VpnGw2 or higher (Active-Active + BGP)

---

## Architecture Overview

![Architecture Diagram — Palo Alto to Azure BGP Dual-ISP](images/diagram-architecture.png)

```
┌──────────────────────────────────────────────┐
│           Azure VNet: 10.100.0.0/16          │
│                                              │
│   Virtual Network Gateway (Active-Active)    │
│   ASN: 65515                                 │
│   Instance1 IP: 203.0.113.10                 │
│   Instance2 IP: 203.0.113.11                 │
│   APIPA BGP1:   169.254.21.1                 │
│   APIPA BGP2:   169.254.22.1                 │
└────────────┬────────────────────┬────────────┘
             │  IPsec Tunnel 1    │  IPsec Tunnel 2
             │  (BGP LP 200)      │  (BGP LP 100 + AS-prepend)
             ▼                    ▼
     ISP-Primary              ISP-Secondary
     198.51.100.10            198.51.100.20
             │                    │
             └──────────┬─────────┘
                        ▼
        ┌───────────────────────────────┐
        │  Palo Alto Firewall           │
        │  Advanced Routing Engine      │
        │  On-prem ASN: 65001           │
        │  tunnel.1: 169.254.21.2/30    │
        │  tunnel.2: 169.254.22.2/30    │
        └───────────────┬───────────────┘
                        │
               On-Prem LAN: 10.10.0.0/16
```

**How failover works:**
- ISP-Primary carries all traffic (Local-Preference 200 inbound; clean advertisement outbound)
- ISP-Secondary is hot-standby (Local-Preference 100 inbound; AS-path prepend outbound so Azure also prefers ISP-Primary)
- Both tunnels stay UP — BGP policy decides which path wins. No manual intervention needed.

---

## Reference Values (Replace with yours)

| Parameter | ISP-Primary (Tunnel 1) | ISP-Secondary (Tunnel 2) |
|-----------|------------------------|--------------------------|
| On-prem Public IP | `198.51.100.10` | `198.51.100.20` |
| Azure VNG Public IP | `203.0.113.10` | `203.0.113.11` |
| APIPA BGP – Azure side | `169.254.21.1` | `169.254.22.1` |
| APIPA BGP – On-prem side | `169.254.21.2` | `169.254.22.2` |
| On-prem ASN | `65001` | `65001` |
| Azure ASN | `65515` | `65515` |
| On-prem LAN advertised | `10.10.0.0/16` | `10.10.0.0/16` |
| Azure VNet advertised | `10.100.0.0/16` | `10.100.0.0/16` |
| IKE Version | IKEv2 | IKEv2 |
| Tunnel Priority | Primary (LP 200) | Standby (LP 100 + prepend) |

> **Note:** `203.0.113.x` and `198.51.100.x` are RFC 5737 documentation ranges. Replace with your actual public IPs.

---

## Prerequisites

### Azure
- [ ] Azure subscription with Contributor access
- [ ] VNet created (e.g., `10.100.0.0/16`)
- [ ] `GatewaySubnet` created inside VNet (minimum `/27`)
- [ ] VPN Gateway SKU: **VpnGw2 or higher**

### Palo Alto Firewall
- [ ] PAN-OS **10.2+** with Advanced Routing Engine enabled
- [ ] Two internet-facing interfaces — one per ISP
- [ ] IKE Crypto Profile and IPsec Crypto Profile already defined (IKEv2 recommended)
- [ ] Tunnel interfaces created: `tunnel.1` (ISP-Primary), `tunnel.2` (ISP-Secondary)

### Network
- [ ] Pre-shared keys agreed for both tunnels (use different keys per tunnel)
- [ ] Firewall policy permitting UDP 500/4500 from both ISP IPs to Azure
- [ ] TCP 179 (BGP) allowed between APIPA peers inside the tunnel

---

## Part 1: Azure Configuration

### Step 1.1 — Create Virtual Network Gateway

**Path:** Azure Portal → Virtual Network Gateway → `+ Create`

| Setting | Value |
|---------|-------|
| Gateway Type | VPN |
| VPN Type | Route-Based |
| SKU | VpnGw2 or higher |
| Generation | Generation2 |
| Enable Active-Active | ✅ Yes |
| First Public IP | `PIP-VNG-Instance1` |
| Second Public IP | `PIP-VNG-Instance2` |
| Configure BGP ASN | ✅ Yes |
| ASN | `65515` |
| APIPA BGP IP – Instance 1 | `169.254.21.1` |
| APIPA BGP IP – Instance 2 | `169.254.22.1` |

> **After creation:** Note both public IPs assigned to Instance1 and Instance2. These replace `203.0.113.10` and `203.0.113.11` in this guide.

---

### Step 1.2 — Create Local Network Gateways

You need one LNG per ISP link. LNGs represent your on-prem firewall from Azure's perspective.

**Path:** Azure Portal → Local Network Gateways → `+ Create`

**LNG-ISP-Primary:**

| Setting | Value |
|---------|-------|
| Name | `LNG-ISP-Primary` |
| IP Address | `198.51.100.10` (ISP-Primary on-prem public IP) |
| Address Space | *(leave blank — BGP handles routing)* |
| Configure BGP | ✅ Yes |
| ASN | `65001` |
| BGP Peer IP | `169.254.21.2` (Palo Alto tunnel.1 APIPA) |

**LNG-ISP-Secondary:**

| Setting | Value |
|---------|-------|
| Name | `LNG-ISP-Secondary` |
| IP Address | `198.51.100.20` (ISP-Secondary on-prem public IP) |
| Address Space | *(leave blank)* |
| Configure BGP | ✅ Yes |
| ASN | `65001` |
| BGP Peer IP | `169.254.22.2` (Palo Alto tunnel.2 APIPA) |

---

### Step 1.3 — Create VPN Connections

**Path:** Virtual Network Gateway → `<your VNG>` → Connections → `+ Add`

**Connection 1 – ISP-Primary:**

| Setting | Value |
|---------|-------|
| Name | `Conn-ISP-Primary` |
| Connection Type | Site-to-site (IPsec) |
| Local Network Gateway | `LNG-ISP-Primary` |
| Shared Key (PSK) | `<strong unique PSK>` |
| Enable BGP | ✅ Yes |
| IKE Protocol | IKEv2 |

**Connection 2 – ISP-Secondary:**

| Setting | Value |
|---------|-------|
| Name | `Conn-ISP-Secondary` |
| Connection Type | Site-to-site (IPsec) |
| Local Network Gateway | `LNG-ISP-Secondary` |
| Shared Key (PSK) | `<different strong PSK>` |
| Enable BGP | ✅ Yes |
| IKE Protocol | IKEv2 |

> **Tip:** In Active-Active mode, Azure automatically maps Instance1 → Connection1 and Instance2 → Connection2.

---

## Part 2: Palo Alto Configuration

All steps use the **Advanced Routing Engine (ARE)** — navigate via **Network → Routing** in PAN-OS 10.2+.

---

### Step 2.1 — IKE Gateways

**Path:** Network → Network Profiles → IKE Gateways → Add

**IKE-GW-ISP-Primary:**

| Setting | Value |
|---------|-------|
| Name | `IKE-GW-ISP-Primary` |
| Version | IKEv2 only mode |
| Interface | `ethernet1/1` *(ISP-Primary-facing)* |
| Local IP | `198.51.100.10` |
| Peer IP | `203.0.113.10` *(Azure VNG Instance1)* |
| Pre-Shared Key | `<PSK matching Azure Connection1>` |
| IKE Crypto Profile | `<your profile>` |

**IKE-GW-ISP-Secondary:**

| Setting | Value |
|---------|-------|
| Name | `IKE-GW-ISP-Secondary` |
| Version | IKEv2 only mode |
| Interface | `ethernet1/2` *(ISP-Secondary-facing)* |
| Local IP | `198.51.100.20` |
| Peer IP | `203.0.113.11` *(Azure VNG Instance2)* |
| Pre-Shared Key | `<PSK matching Azure Connection2>` |
| IKE Crypto Profile | `<your profile>` |

---

### Step 2.2 — IPsec Tunnels

**Path:** Network → IPsec Tunnels → Add

| Name | Tunnel Interface | IKE Gateway |
|------|-----------------|-------------|
| `IPSEC-Azure-ISP-Primary` | `tunnel.1` | `IKE-GW-ISP-Primary` |
| `IPSEC-Azure-ISP-Secondary` | `tunnel.2` | `IKE-GW-ISP-Secondary` |

No proxy IDs needed — BGP handles route negotiation.

---

### Step 2.3 — Assign APIPA IPs to Tunnel Interfaces

**Path:** Network → Interfaces → Tunnel → `<interface>` → IPv4

| Interface | IP Address |
|-----------|------------|
| `tunnel.1` | `169.254.21.2/30` |
| `tunnel.2` | `169.254.22.2/30` |

> **Why /30?** Azure uses /30 subnets for APIPA BGP peers. The `.1` address is Azure, `.2` is on-prem.

---

### Step 2.4 — BGP General Settings

**Path:** Network → Logical Router → Default → BGP → General

| Setting | Value |
|---------|-------|
| Enable BGP | ✅ |
| Local AS Number | `65001` |
| Install Route | ✅ (installs BGP routes into RIB) |
| Enforce First AS | ✅ (security — rejects routes where first AS ≠ peer ASN) |
| ECMP | Disabled (active/standby design) |
| Router ID | `10.10.0.1` *(or any unique IP)* |

---

### Step 2.5 — Advertise Local Network

**Path:** Network → Logical Router → Default → BGP → Network → `+ Add`

| Setting | Value |
|---------|-------|
| Network | `10.10.0.0/16` |
| Always Advertise | ✅ |

---

### Step 2.6 — Prefix Lists

**Path:** Network → Routing → Routing Profiles → Filters → Prefix List

| Prefix List | Seq | Action | Prefix | Purpose |
|-------------|-----|--------|--------|---------|
| `PL-AZURE-IN` | 5 | Permit | `10.100.0.0/16` | Accept Azure VNet routes |
| `PL-AZURE-IN` | 10 | Deny | `0.0.0.0/0` | Block default route injection |
| `PL-LOCAL-OUT` | 5 | Permit | `10.10.0.0/16` | Advertise on-prem LAN |

---

### Step 2.7 — Route Maps

**Path:** Network → Routing → Routing Profiles → Filters → Route Maps

Route maps control BGP attribute manipulation — local preference for inbound policy, AS-path prepend to influence Azure's outbound path selection.

![BGP Policy Flow — Inbound and Outbound Route Maps](images/diagram-bgp-policy.png)

```
Route Map Policy Summary:
─────────────────────────────────────────────────────────────────
  ISP-Primary  INBOUND  → match PL-AZURE-IN → set LP = 200
  ISP-Secondary INBOUND → match PL-AZURE-IN → set LP = 100
  ISP-Primary  OUTBOUND → match PL-LOCAL-OUT → (no changes)
  ISP-Secondary OUTBOUND → match PL-LOCAL-OUT → AS-prepend x3
─────────────────────────────────────────────────────────────────
```

**RM-ISP-Primary-In**

| Tab | Setting | Value |
|-----|---------|-------|
| General | Action | Permit |
| MATCH | Prefix List | `PL-AZURE-IN` |
| SET | Local-Preference | `200` |

**RM-ISP-Secondary-In**

| Tab | Setting | Value |
|-----|---------|-------|
| General | Action | Permit |
| MATCH | Prefix List | `PL-AZURE-IN` |
| SET | Local-Preference | `100` |

**RM-ISP-Primary-Out**

| Tab | Setting | Value |
|-----|---------|-------|
| General | Action | Permit |
| MATCH | Prefix List | `PL-LOCAL-OUT` |
| SET | *(leave empty)* | — |

**RM-ISP-Secondary-Out**

| Tab | Setting | Value |
|-----|---------|-------|
| General | Action | Permit |
| MATCH | Prefix List | `PL-LOCAL-OUT` |
| SET | AS Path Prepend | `65001 65001 65001` |

> Three prepends make Azure strongly prefer ISP-Primary for return traffic.

---

### Step 2.8 — BGP Filtering Profiles

**Path:** Network → Routing → Routing Profiles → BGP Filtering → Add

BGP Filtering Profiles bind prefix lists and route maps together and are applied per peer group.

**BGP-FP-ISP-Primary:**

| Direction | Prefix List | Route Map |
|-----------|-------------|-----------|
| Inbound | `PL-AZURE-IN` | `RM-ISP-Primary-In` |
| Outbound | `PL-LOCAL-OUT` | `RM-ISP-Primary-Out` |

**BGP-FP-ISP-Secondary:**

| Direction | Prefix List | Route Map |
|-----------|-------------|-----------|
| Inbound | `PL-AZURE-IN` | `RM-ISP-Secondary-In` |
| Outbound | `PL-LOCAL-OUT` | `RM-ISP-Secondary-Out` |

---

### Step 2.9 — BGP Peer Groups

**Path:** Network → Logical Router → Default → BGP → Peer Group → `+ Add`

| Name | Type | BGP Filtering Profile | Soft Reset |
|------|------|-----------------------|------------|
| `Azure-Peer-ISP-Primary` | EBGP | `BGP-FP-ISP-Primary` | ✅ |
| `Azure-Peer-ISP-Secondary` | EBGP | `BGP-FP-ISP-Secondary` | ✅ |

---

### Step 2.10 — BGP Peers

**Path:** Network → Logical Router → Default → BGP → Peer Group → `<group>` → Add Peer

**Peer in Azure-Peer-ISP-Primary:**

| Setting | Value |
|---------|-------|
| Name | `Peer-Azure-ISP-Primary` |
| Peer AS | `65515` |
| Local Address | `169.254.21.2` (tunnel.1) |
| Peer Address | `169.254.21.1` (Azure Instance1) |
| Multi-hop | `1` |
| Enable | ✅ |

**Peer in Azure-Peer-ISP-Secondary:**

| Setting | Value |
|---------|-------|
| Name | `Peer-Azure-ISP-Secondary` |
| Peer AS | `65515` |
| Local Address | `169.254.22.2` (tunnel.2) |
| Peer Address | `169.254.22.1` (Azure Instance2) |
| Multi-hop | `1` |
| Enable | ✅ |

> **Commit your changes before moving to verification.**

---

## Part 3: Verification

### Palo Alto CLI Checks

```bash
# Check BGP peer status — both should show "Established"
> show advanced-routing bgp peer status

# View BGP route table — should see 10.100.0.0/16 from both peers
> show advanced-routing bgp route

# Check RIB — ISP-Primary route should be installed (LP 200 wins)
> show advanced-routing bgp loc-rib-detail

# Routes received from each peer
> show advanced-routing bgp peer received-routes peer Peer-Azure-ISP-Primary
> show advanced-routing bgp peer received-routes peer Peer-Azure-ISP-Secondary

# Routes advertised to each peer — secondary should show AS-prepend
> show advanced-routing bgp peer advertised-routes peer Peer-Azure-ISP-Primary
> show advanced-routing bgp peer advertised-routes peer Peer-Azure-ISP-Secondary

# Confirm AS-prepend is in outbound RIB
> show advanced-routing bgp rib-out-detail

# IPsec tunnel health
> show vpn ike-sa
> show vpn ipsec-sa
```

### Azure Portal Checks

**Path:** Virtual Network Gateway → Monitoring → BGP Peers

- Both peers (`169.254.21.2` and `169.254.22.2`) → Status: **Connected**
- Routes Received: `10.10.0.0/16` visible from both peers
- ISP-Primary AS path: `65001` (short)
- ISP-Secondary AS path: `65001 65001 65001 65001` (prepended)

---

## Failover Behaviour

| Event | Expected Behaviour |
|-------|-------------------|
| ISP-Primary tunnel drops | DPD detects failure → BGP tears down → ISP-Primary routes withdrawn → ISP-Secondary (LP 100) becomes best path → traffic reroutes within hold-time |
| ISP-Primary recovers | BGP re-establishes → LP 200 routes reinstalled → traffic reverts automatically |
| ISP-Secondary tunnel drops | No traffic impact — ISP-Primary continues. Only ISP-Secondary BGP session drops |
| Both tunnels drop | All Azure routing lost. Restores when either tunnel recovers |

> **Speed up failover:** Reduce BGP Keepalive to `10s`, Hold-Time to `30s` under Peer settings. Enable **BFD** (PAN-OS 10.2+ supports BFD for BGP) for sub-second detection.

---

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| BGP stays Idle/Active | PSK mismatch or IKE Phase 1 failure | Verify PSK on both sides; check IKE proposals match |
| BGP Established but no routes | Prefix list or route map blocking | Check `PL-AZURE-IN`; verify network statement exists |
| Only one tunnel active | APIPA peer IP mismatch on LNG | Verify APIPA peer IPs match Palo Alto tunnel interface IPs |
| Asymmetric routing | LP or AS-prepend misconfigured | Re-check `RM-ISP-Secondary-Out` prepend and `RM-ISP-Primary-In` LP=200 |
| Azure shows both peers down | Active-Active not enabled or wrong public IPs | Verify Active-Active and both VNG public IPs |
| Route missing from Palo Alto RIB | Install Route not checked | Enable Install Route under BGP General |

### Debug Commands

```bash
# IKE debug
> debug ike global on debug
> tail follow yes mp-log ikemgr.log

# BGP debug
> debug routing bgp all
> show advanced-routing log bgp

# Disable when done
> debug ike global off
> debug routing bgp reset
```

---

## Naming Convention Reference

| Object | Example Name | Notes |
|--------|-------------|-------|
| Azure VNG | `VNG-OnPrem-BGP` | Add region if multi-site |
| Azure LNG | `LNG-ISP-Primary` / `LNG-ISP-Secondary` | One per ISP |
| Azure Connection | `Conn-ISP-Primary` / `Conn-ISP-Secondary` | |
| IKE Gateway | `IKE-GW-ISP-Primary` | |
| IPsec Tunnel | `IPSEC-Azure-ISP-Primary` | |
| Prefix List | `PL-AZURE-IN` / `PL-LOCAL-OUT` | Direction suffix |
| Route Map | `RM-ISP-Primary-In` / `RM-ISP-Secondary-Out` | ISP + direction |
| BGP Filter Profile | `BGP-FP-ISP-Primary` | |
| BGP Peer Group | `Azure-Peer-ISP-Primary` | |

---

## Glossary

| Term | Meaning |
|------|---------|
| **APIPA** | 169.254.x.x range — Azure uses this for BGP peering over IPsec tunnels |
| **ARE** | Advanced Routing Engine — Palo Alto's routing stack in PAN-OS 10.2+ |
| **ASN** | Autonomous System Number — identifies a BGP domain |
| **EBGP** | External BGP — sessions between peers in different ASNs |
| **LP** | Local Preference — internal BGP attribute; higher = preferred exit |
| **AS-Path Prepend** | Artificially lengthen AS path so peers prefer a shorter (better) path |
| **BGP Filtering Profile** | Palo Alto ARE object combining prefix lists + route maps per peer group |
| **VNG** | Azure Virtual Network Gateway — managed VPN/BGP endpoint |
| **LNG** | Azure Local Network Gateway — represents on-prem endpoint in Azure |
| **DPD** | Dead Peer Detection — IKE mechanism to detect failed tunnel peers |
| **BFD** | Bidirectional Forwarding Detection — sub-second failure detection for BGP |

---

## Tags
`#networking` `#azure` `#paloalto` `#bgp` `#vpn` `#devops` `#cloud` `#sitetosite` `#ipsec` `#runbook`

---

*This is a generic reference runbook. Always validate against your specific environment before production deployment. IPs in this guide use RFC 5737 documentation ranges.*
