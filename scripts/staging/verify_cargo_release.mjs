/** Read-only staging release gate. No production URL, payload logging or data mutation. */
import { readFile } from 'node:fs/promises'
import { pathToFileURL } from 'node:url'
const api = 'https://dhole-api.customcodecr.com'
const web = 'https://dhole.customcodecr.com'
const services = { gateway:'DholeApiGateway',auth:'DholeAuthService',config:'DholeConfigService',
  operations:'DholeOperationsService',pricing:'DholePricingService',storage:'DholeStorageService' }
const scope = (test,label) => { if(!test) throw Error(label) }
async function json(url) {
  const r=await fetch(url,{method:'GET',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(15000),
    headers:{'Cache-Control':'no-store'}})
  return {status:r.status,data:r.ok?await r.json():null}
}
// These legacy health endpoints do not expose their assembly version. Require
// the exact successful staging run for their integrated commit instead.
const legacyHealth = new Set(['auth','config','pricing','storage'])
export async function verifyDeploymentEvidence(components, request=json) {
  for(const service of legacyHealth) {
    const name=services[service], component=components.find(c=>c.component===name)
    scope(component?.repository==='CustomCodeCR/'+name && /^[a-f0-9]{40}$/.test(component.developMergeSha||'') &&
      Number.isSafeInteger(component.stagingRunId),'Missing exact deployment evidence for '+service)
    const run=await request('https://api.github.com/repos/CustomCodeCR/'+name+'/actions/runs/'+component.stagingRunId)
    const data=run.data
    scope(run.status===200 && data?.head_sha===component.developMergeSha &&
      data?.head_branch==='develop' && data?.event==='push' && data?.status==='completed' &&
      data?.conclusion==='success' && /^Deploy Dhole .* - Staging$/.test(data?.name||''),'Deployment evidence not ready for '+service)
  }
}
export async function verifyVersions(versions,request=json,requiredServices=Object.keys(services)) {
  const front=await request(web+'/version.json?release='+encodeURIComponent(versions.DholeWeb)+'&check='+Date.now())
  scope(front.status===200 && front.data?.version===versions.DholeWeb && front.data?.channel==='staging','Web version/channel not ready (HTTP '+front.status+', version '+(front.data?.version||'unknown')+', channel '+(front.data?.channel||'unknown')+')')
  for(const service of requiredServices) {
    const component=services[service]
    const result=await request(api+'/api/health/'+service)
    const reported=result.data?.version
    const validVersion=reported===versions[component] ||
      (reported==null && legacyHealth.has(service) && result.data?.service===component)
    scope(result.status===200 && validVersion &&
      ['Ready','Healthy','UP','healthy','ready'].includes(result.data?.status),service+' version/readiness not ready')
  }
}
// No application credentials are accepted by this gate. Exact deployed CI
// evidence is independent of a user's identity or shared operational records.
export async function verifyOperationsCi(evidence,request=json) {
  scope(/^[a-f0-9]{40}$/.test(evidence?.commit||'') && Number.isSafeInteger(evidence?.ciRunId)
    && Number.isSafeInteger(evidence?.deployRunId),'Missing exact Operations CI/deploy evidence')
  const root='https://api.github.com/repos/CustomCodeCR/DholeOperationsService/actions/runs/'
  for(const [id,name] of [[evidence.ciRunId,'Dhole Operations Build and Test'],[evidence.deployRunId,'Deploy Dhole Operations - Staging']]) {
    const r=await request(root+id)
    scope(r.status===200 && r.data?.head_sha===evidence.commit && r.data?.head_branch==='develop' &&
      r.data?.event==='push' && r.data?.name===name && r.data?.status==='completed' &&
      r.data?.conclusion==='success','Exact Operations evidence failed: '+name)
  }
  const jobs=await request(root+evidence.ciRunId+'/jobs')
  scope(jobs.status===200 && jobs.data?.jobs?.some(j=>j.name==='build-test' && j.conclusion==='success' &&
    j.steps?.some(step=>step.name==='Test' && step.conclusion==='success')),
    'Operations PostgreSQL test job not successful')
}
export async function verifyAnonymousDenial(request=json) {
  const path=api+'/api/operations/cases/7ca50b63-8faa-497e-a867-6152533f8daa/cargo-detail/?stage=COORDINACION_ORIGEN'
  const denied=await request(path)
  scope([401,403].includes(denied.status),'Anonymous cargo read is not denied')
}
async function main() {
  const manifest=JSON.parse(await readFile(new URL('../../release-manifest.json',import.meta.url),'utf8'))
  const confirmationPatch=['DH-20261223-OPERATIONS-CARGO-CONFIRM-7302','DH-20261224-CARGO-QA-NO-TOKEN-7303'].includes(manifest.releaseId)
  const optionalDimensions=confirmationPatch || ['DH-20261223-OPERATIONS-OPTIONAL-DIMENSIONS-7298',
    'DH-20261229-OPERATIONS-EQUIPMENT-CARGO-74725'].includes(manifest.releaseId)
  if(!optionalDimensions && !['DH-20261220-CARGO-DETAIL-7220','DH-20261220-CARGO-DETAIL-7221','DH-20261220-CARGO-UX-7222','DH-20261220-OPERATIONAL-EDIT-7223','DH-20261220-OPERATIONAL-REGRESSIONS-7224','DH-20261220-CARGO-PLANNING-7225'].includes(manifest.releaseId)) return
  const versions=Object.fromEntries(manifest.components.map(c=>[c.component,c.version]))
  let last
  for(let attempt=0;attempt<30;attempt++) {
    try {await verifyVersions(versions,json,optionalDimensions?['operations']:undefined); last=null; break}
    catch(error) { last=error; console.log('Waiting for coordinated staging versions: '+error.message); await new Promise(r=>setTimeout(r,30000)) }
  }
  if(last) throw last
  if(!optionalDimensions) await verifyDeploymentEvidence(manifest.components)
  console.log(optionalDimensions
    ? 'PASS: exact staging Web and Operations versions and Operations readiness'
    : 'PASS: public staging versions, health and exact commit deployment evidence for legacy health endpoints')
  await verifyAnonymousDenial()
  if(confirmationPatch) {
    await verifyOperationsCi(manifest.operationsCargoQa7303?.operationsEvidence)
    console.log('PASS: exact Operations CI and staging deployment, including PostgreSQL test step')
  }
  console.log('PASS: anonymous cargo access denied; authenticated UI is not claimed by this credential-free gate')
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)
  main().catch(e=>{console.error('FAIL: '+e.message);process.exitCode=1})
