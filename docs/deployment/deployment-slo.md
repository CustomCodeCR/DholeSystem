# DHOLE deployment SLO: < 300 seconds

## Definition
A successful push deployment must complete its actual deployment/health checks in under 300 seconds measured from GitHub Actions creation through the last job completion, including queue. Failed, cancelled and superseded executions are not passing deployments. Manual approvals and exceptional data migrations must be reported separately, not counted as successes or bypassed to hit the target. No claim of this SLO until staging measurements prove it.

## Staging release
- Web, Pricing and Operations continue compiling in hosted runners: previous failures showed Docker Hub and DNS reliability issues on the server. Exact commit artifact, SHA256 and image-tag checks are mandatory. Primary download and clean retry each have a one-minute limit.
- Other services use local warm base-image cache on pushes and refresh upstream base images on explicit manual dispatch. Refresh at least weekly and on security advisories; cold-cache or network failure may exceed target. DataExtraction keeps shared API/worker BuildKit bake.
- Bound external predeployment steps; never kill migrations or rollback merely to achieve a green timer. Agent backup/drain/schema/rollback remains mandatory. Reports builds both images before replacing containers and retains runtime test.
- Every candidate records duration and outcome in GitHub job summary, including queue when run metadata is available.

## Runner capacity
The measured baseline includes queue delays exceeding 10 minutes. A single available runner cannot guarantee a five-minute SLO during simultaneous pushes. Do not merge all eighteen candidates into staging at once. Validate in small batches, prioritizing the Web regression. A dedicated staging runner pool and off-host build capacity are the next capacity action: first measure existing CPU, memory, disk IO and production load. Register distinct runners with unique work directories, non-root service accounts and explicit staging-only labels. Do not reuse production runner credentials or run shared stateful infra, Agent/Hermes, or Dynamics/Gateway changes concurrently until common locking is in place. Never give untrusted PR jobs access to the Docker host. Runner registration needs approved organization-level authorization and host administration; this release does not provision runners or change production routing.

## Evidence
Run from an authorized operator environment with a read-only Actions token scoped to the manifest repositories (do not store or print credentials):
```bash
python3 scripts/deployment/measure_deploy_slo.py --branch develop --strict
```
The report distinguishes actual deploy steps, queue/orchestration and active time, failures and unknown results. Strict mode is nonzero if any service has no verified passing result. Use repeated successful staging runs including representative concurrent pushes before promoting to master. Record actual run IDs and timings in the release manifest. No new .env variables required.
