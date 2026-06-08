# Contributing

Thanks for taking the time to improve this runbook. Contributions of all kinds are welcome.

## What We Need Help With

- **Corrections** — wrong steps, outdated UI paths, incorrect CLI syntax
- **Additions** — BFD configuration, ECMP multi-path, Azure Route Server integration, PAN-OS CLI automation
- **New scenarios** — Active-Active (not just standby), third ISP, SD-WAN integration
- **Alternative approaches** — redistribution policy instead of network statements, route reflectors

## How to Contribute

1. **Fork** the repository
2. **Create a branch**: `git checkout -b fix/bgp-peer-group-steps`
3. **Make your changes** — keep the same formatting style (Markdown tables, code blocks)
4. **Test your steps** in a real or lab environment if possible
5. **Open a Pull Request** — describe what you changed and why

## Style Guidelines

- Use generic names (`ISP-Primary`, `ISP-Secondary`) — never real ISP names or client IPs
- Use RFC 5737 documentation ranges for example IPs (`198.51.100.x`, `203.0.113.x`)
- Keep tables aligned and readable
- CLI commands go in fenced code blocks with no `$` prefix (PAN-OS uses `>`)
- Note the PAN-OS version if a feature is version-specific

## Reporting Issues

Use the issue template to report errors, unclear steps, or missing content.
