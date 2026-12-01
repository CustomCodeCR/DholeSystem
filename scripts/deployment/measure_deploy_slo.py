#!/usr/bin/env python3
"""Read-only deployment SLO report for manifest repositories. Requires Actions read token."""
import argparse
import datetime as dt
import json
import os
from pathlib import Path
import urllib.request
import urllib.parse
import urllib.error

def ts(raw):
    return dt.datetime.fromisoformat(raw.replace("Z", "+00:00")).timestamp()

def measure(run, jobs, target=300):
    start = ts(run["created_at"])
    intervals = sorted((ts(j["started_at"]), ts(j["completed_at"])) for j in jobs
                       if j.get("started_at") and j.get("completed_at"))
    if not intervals or run.get("status") != "completed":
        return {"runId": run["id"], "status": run.get("status"), "sloMet": None}
    end = max(b for _, b in intervals)
    union = []
    for a,b in intervals:
        if union and a <= union[-1][1]:
            union[-1][1] = max(union[-1][1], b)
        else:
            union.append([a,b])
    elapsed = max(0, round(end-start))
    active = round(sum(b-a for a,b in union))
    actual_deploy = any(
        j.get("name") == "deploy" and any(
            step.get("conclusion") == "success" and
            (step.get("name","").startswith("Deploy ") or step.get("name","").startswith("Recreate gateway") or
             step.get("name","") == "Verify public Cloudflare staging routes")
            for step in j.get("steps", []))
        for j in jobs)
    conclusion = run.get("conclusion")
    return {"runId": run["id"], "status": "completed", "conclusion": conclusion,
            "actualDeployStepObserved": actual_deploy, "elapsedSeconds": elapsed,
            "activeJobSeconds": active, "queueAndOrchestrationSeconds": max(0,elapsed-active),
            "runners": sorted({j["runner_name"] for j in jobs if j.get("runner_name")}),
            "sloMet": conclusion == "success" and actual_deploy and elapsed < target}

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", default="release-manifest.json")
    parser.add_argument("--branch", choices=["develop","master"], default="develop")
    parser.add_argument("--target", type=int, default=300)
    parser.add_argument("--strict", action="store_true", help="Exit nonzero for any failed, unknown or slow result")
    args = parser.parse_args()
    token = os.environ.get("GH_TOKEN")
    if not token:
        parser.error("Set GH_TOKEN to an authorized read-only GitHub Actions token; never print it")
    manifest = json.loads(Path(args.manifest).read_text())
    def get(path):
        request = urllib.request.Request("https://api.github.com/"+path,
            headers={"Authorization":"Bearer "+token,"Accept":"application/vnd.github+json","User-Agent":"dhole-deploy-slo"})
        with urllib.request.urlopen(request,timeout=10) as response:
            return json.load(response)
    results=[]
    for c in manifest["components"]:
        repo=c["repository"]
        try:
            query=urllib.parse.urlencode({"branch":args.branch,"event":"push","per_page":50})
            runs=get("repos/"+repo+"/actions/runs?"+query)["workflow_runs"]
            run=next((r for r in runs if "deploy" in r["name"].lower() and
                ("staging" in r["name"].lower() if args.branch=="develop" else "production" in r["name"].lower()
                 or r["name"].startswith("Deploy Dynamics Connector"))),None)
            if run is None and c["component"]=="DholeDynamicsConnectorService":
                run=next((r for r in runs if r["name"].startswith("Deploy Dynamics Connector")),None)
            if run is None:
                result={"status":"no-recent-run","sloMet":None}
            else:
                jobs=get("repos/"+repo+"/actions/runs/"+str(run["id"])+"/jobs?per_page=100")["jobs"]
                result=measure(run,jobs,args.target)
            results.append({"component":c["component"],**result})
        except (urllib.error.URLError, ValueError, KeyError, TimeoutError) as exc:
            results.append({"component":c["component"],"status":"unavailable","errorType":type(exc).__name__,"sloMet":None})
    print(json.dumps({"targetSeconds":args.target,"branch":args.branch,"results":results},indent=2))
    return int(args.strict and any(r.get("sloMet") is not True for r in results))

if __name__=="__main__":
    raise SystemExit(main())
