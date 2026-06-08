#!/usr/bin/env bash
# =============================================================================
#  Palo Alto → Azure BGP Runbook — CLI Verification Reference
#  Run these commands in PAN-OS operational mode (> prompt)
#  All commands use the Advanced Routing Engine (ARE) — PAN-OS 10.2+
# =============================================================================

# -----------------------------------------------------------------------------
#  1. BGP SESSION STATUS
# -----------------------------------------------------------------------------

# Check all BGP peer states — both should show "Established"
show advanced-routing bgp peer status

# Detailed peer info (timers, prefix counts, uptime)
show advanced-routing bgp peer detail

# -----------------------------------------------------------------------------
#  2. BGP ROUTE TABLE
# -----------------------------------------------------------------------------

# Show all BGP-learned routes
show advanced-routing bgp route

# Show the Local RIB (installed routes) — ISP-Primary (LP 200) should win
show advanced-routing bgp loc-rib-detail

# Show routes received from ISP-Primary peer
show advanced-routing bgp peer received-routes peer Peer-Azure-ISP-Primary

# Show routes received from ISP-Secondary peer
show advanced-routing bgp peer received-routes peer Peer-Azure-ISP-Secondary

# Show routes advertised to ISP-Primary (should be clean — no AS-prepend)
show advanced-routing bgp peer advertised-routes peer Peer-Azure-ISP-Primary

# Show routes advertised to ISP-Secondary (should show AS-path prepend x3)
show advanced-routing bgp peer advertised-routes peer Peer-Azure-ISP-Secondary

# Show outbound RIB (confirm AS-prepend applied on ISP-Secondary)
show advanced-routing bgp rib-out-detail

# -----------------------------------------------------------------------------
#  3. IPSEC TUNNEL STATUS
# -----------------------------------------------------------------------------

# IKE Security Associations (Phase 1)
show vpn ike-sa

# IPsec Security Associations (Phase 2)
show vpn ipsec-sa

# IPsec tunnel statistics (bytes in/out)
show vpn ipsec-sa detail

# -----------------------------------------------------------------------------
#  4. ROUTING TABLE
# -----------------------------------------------------------------------------

# Show main routing table — confirm 10.100.0.0/16 via tunnel.1
show routing route

# Show route for specific prefix
show routing route destination 10.100.0.0/16

# -----------------------------------------------------------------------------
#  5. DEBUG — IKE (run then check logs; disable when done)
# -----------------------------------------------------------------------------

# Enable IKE debug
debug ike global on debug

# Stream IKE manager log
tail follow yes mp-log ikemgr.log

# Disable IKE debug
debug ike global off

# -----------------------------------------------------------------------------
#  6. DEBUG — BGP (run then check logs; disable when done)
# -----------------------------------------------------------------------------

# Enable BGP debug
debug routing bgp all

# View BGP log
show advanced-routing log bgp

# Disable BGP debug
debug routing bgp reset

# -----------------------------------------------------------------------------
#  7. FAILOVER TEST
# -----------------------------------------------------------------------------

# Force ISP-Primary BGP session down (test failover — re-enable after test)
# set advanced-routing bgp peer-group Azure-Peer-ISP-Primary peer Peer-Azure-ISP-Primary disable

# Confirm ISP-Secondary route is now installed in RIB
show advanced-routing bgp loc-rib-detail

# Re-enable ISP-Primary peer
# set advanced-routing bgp peer-group Azure-Peer-ISP-Primary peer Peer-Azure-ISP-Primary enable

# =============================================================================
#  END OF CLI REFERENCE
# =============================================================================
