# Post-mortem: High 5xx error rate in demo-dev

- **Date / duration:** 2026-11-28, about 10 minutes (14:56 to ~15:06 UTC)
- **Severity:** SEV3 (non-production environment, controlled drill)
- **Author:** aleksandrams2024
- **Status:** Reviewed

## Summary
During a planned chaos drill, the `demo-app` service in `demo-dev` returned HTTP 500 for ~86% of requests for about 10 minutes. Production (`demo-prod`) was not affected.

## Impact
- ~86% of requests to `demo-dev` failed (peak error ratio 0.867).
- No user-facing impact: dev environment only. `demo-prod` error ratio stayed at 0 and its alert stayed inactive.
- Had this been production with a 99.9% monthly availability SLO (~43 min of error budget), 10 minutes at 86% errors would have consumed roughly 20% of the monthly budget.

## Timeline (UTC)
| Time | Event |
|------|-------|
| 14:56 | Chaos traffic started: repeated calls to `/chaos/error` in demo-dev |
| 14:57 | Grafana "Error ratio (5xx)" panel rises above 60% for demo-dev |
| 14:57 | `DemoAppHighErrorRate` enters PENDING in Prometheus |
| 15:01 | `DemoAppHighErrorRate` FIRING (after the 5 min `for` window), value 0.867 |
| 15:02 | Investigation: traffic source identified as chaos endpoint calls |
| 15:02 | Mitigation: chaos traffic stopped |
| ~15:06 | Error ratio back to 0, alert resolved |

## Root cause
Requests to the `/chaos/error` endpoint, which deliberately returns HTTP 500. The endpoint is enabled only in dev (`chaos: true`); CI verifies it is disabled in prod.
5 whys: errors rose -> requests hit `/chaos/error` -> endpoint enabled in dev by design -> drill generated that traffic -> intended to test detection.

## Detection
- Detected by alert `DemoAppHighErrorRate` (threshold 5% errors over 5 min, `for: 5m`, severity critical), plus the Grafana RED dashboard.
- Time to detect on dashboard: ~1 min. Time to alert firing: ~5 min.
- The alert was actionable: it named the namespace and linked a runbook.

## What went well / what went wrong / where we got lucky
- **Went well:** the alert fired as designed; prod stayed isolated; the dashboard showed the problem within a minute.
- **Went wrong:** no notification channel (Slack/email) is configured in Alertmanager, so the alert was only visible in the UI.
- **Lucky:** it was a dev environment.

## Action items
| Action | Type (prevent/detect/mitigate) | Owner | Due |
|--------|-------------------------------|-------|-----|
| Configure an Alertmanager receiver (Slack or email) | detect | aleksandrams2024 | next session |
| Add a short runbook section per alert with first diagnostic commands | mitigate | aleksandrams2024 | next session |
| Define an explicit SLO and error-budget panel in Grafana | detect | aleksandrams2024 | backlog |

## Lessons learned
The `for: 5m` window avoids paging on short spikes but delays detection; dashboards catch issues sooner. Keeping chaos endpoints off in prod (checked in CI) contained the blast radius.
