# Incident drill (example to reproduce and document)

Goal: practice detection, root cause analysis and a post-mortem. Run it in `demo-dev` (chaos endpoints are enabled only there).

1. Port-forward (in one terminal: `./scripts/open.sh app`) and generate errors from a second terminal:
   `for i in $(seq 1 900); do curl -s -o /dev/null localhost:8080/chaos/error; sleep 0.5; done`
2. Watch the error ratio panel in Grafana (`./scripts/open.sh grafana` in a third terminal); the `DemoAppHighErrorRate` alert should fire after ~5 minutes.
3. Crash drill: `curl localhost:8080/chaos/crash` at least 3 times within 15 minutes (the alert needs more than 2 restarts). Each crash restarts the container and breaks the port-forward, so wait until the pod is Ready again (`kubectl -n demo-dev get pods -w`) and relaunch the port-forward before the next curl. Then check the restarts and the `DemoAppPodRestarting` alert.
4. Investigate with: `kubectl -n demo-dev logs deploy/demo-app --previous` and `kubectl -n demo-dev describe pod`.
5. Fill in `docs/postmortem-template.md` and commit it as `docs/postmortems/YYYY-MM-DD-<title>.md`.
