# Acceptance tracker

Use [current status](STATUS.md) for the latest builds and the
[gate matrix](prd-gates.md) for outstanding requirements.

## Source33 · 2026-12-10

| Evidence | Result |
| --- | --- |
| Reviewed Windows run | Locked resolutions and analyzers passed. Package 278/278, example 38/38, native 76/76, scene generation 2/2, consumer 5/5. Core line coverage 790/825. |
| Distribution inputs | JS docs build, dependency transition and generated API fixture passed. External implementer compatibility remains open. |
| Four browser cohorts | **Failed** with 428/446 steps. Routes 102/104, variants 220/220, heroes 86/88, interactions 290/308, copies and returns each 210/220. |
| Reference pairing | 564 viewport and eight geometry-only interior pairs. Zero matched optical stages or exact motion phases. |

Source34 had provisional runner changes. Later focused fixes addressed
More relocation, a lingering copy snackbar, disabled range proxies, submenu
reopening and editor focus. Rerun all cohorts on one revision before closing
these failures. Later isolated [visual traces](visual-audit.md) use a different protocol.

Source33 evidence (historical archived revision 95f69352b075e4bdff574cb80312df72b2eb18a5; source path docs/RC1-STATUS-2026-12-10.md, not part of the public Git history)
and quality backlog (historical archived revision 95f69352b075e4bdff574cb80312df72b2eb18a5; source path docs/RC1-QUALITY-BACKLOG.md, not part of the public Git history)
retain the historical gates and failures.

Full acceptance tracker at `c4eb778` (historical archived revision c4eb7780c8e8fe2e3b375141e26f03395100218a; source path docs/acceptance.md, not part of the public Git history).
