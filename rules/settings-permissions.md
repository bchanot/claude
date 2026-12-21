---
paths: ["**/settings.json", "**/settings.local.json"]
---

# Settings permissions: findings go to the user

Applies to `allow`, `ask` and `deny` entries.

A security-review finding on a permission entry is reported to the user with the entry, the risk and the change it suggests. The user decides, editing by hand or naming the change.
Claude never adds, removes, moves, narrows or widens a permission entry on a finding alone.
Claude adds no wildcard interpreter allow and no npx ask unless the user names it; such an entry already there stays until the user removes it or names its removal.
Why the template ships neither: `~/.claude/templates/settings/SETTINGS.md` § Picking a tier.
