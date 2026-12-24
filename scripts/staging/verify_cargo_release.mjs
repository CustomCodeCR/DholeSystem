/** Read-only staging release gate. No production URL, payload logging or data mutation. */
import { readFile } from 'node:fs/promises'
import { pathToFileURL } from 'node:url'
const api = 'https://dhole-api.customcodecr.com'
const web = 'https://dhole.customcodecr.com'
const rs = '\u001e'
const services = { gateway:'DholeApiGateway',auth:'DholeAuthService',config:'DholeConfigService',
  operations:'DholeOperationsService',pricing:'DholePricingService',storage:'DholeStorageService' }
const scope = (test,label) => { if(!test) throw Error(label) }
async function json(url, token, method='GET') {
  const r=await fetch(url,{method,redirect:'error',cache:'no-store',signal:AbortSignal.timeout(15000),
    headers:{'Cache-Control':'no-store',...(token?{Authorization:'Bearer '+token}:{})}})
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
async function joinCase(id,token) {
  const ticket=await json(api+'/api/operations/realtime/ticket',token,'POST')
  scope(ticket.status===200 && /^[A-F0-9]{64}$/.test(ticket.data?.ticket),'Operations ticket unavailable')
  const url=new URL('/hubs/operations',api)
  url.protocol='wss:'
  url.searchParams.set('ticket',ticket.data.ticket)
  return new Promise((resolve,reject)=>{
    const socket=new WebSocket(url)
    let handshake=false,finished=false
    const timer=setTimeout(()=>finish(Error('Operations hub timeout')),15000)
    function finish(err) {
      if(finished) return
      finished=true;clearTimeout(timer);socket.close()
      if(err) reject(err); else resolve()
    }
    socket.addEventListener('open',()=>socket.send(JSON.stringify({protocol:'json',version:1})+rs))
    socket.addEventListener('error',()=>finish(Error('Operations WSS failed')))
    socket.addEventListener('close',()=>finish(Error('Operations WSS closed')))
    socket.addEventListener('message',event=>{
      try {
        for(const frame of String(event.data).split(rs).filter(Boolean)) {
          const msg=JSON.parse(frame)
          if(!handshake) {
            if(msg.error) return finish(Error('Operations protocol denied'))
            handshake=true
            socket.send(JSON.stringify({type:1,invocationId:'1',target:'JoinCase',arguments:[id]})+rs)
          } else if(msg.type===3 && msg.invocationId==='1') return finish(msg.error?Error('Operations case subscription denied'):null)
        }
      } catch { finish(Error('Invalid SignalR frame')) }
    })
  })
}
export async function verifyCargo(token,idtra,request=json,join=joinCase,stagePermissions=false) {
  scope(Boolean(token) && /^IDTRA\d+$/.test(idtra||''),'Staging QA token and test IDTRA required')
  const path=api+'/api/operations/cases'
  const listed=await request(path+'?'+new URLSearchParams({q:idtra,page:'1',pageSize:'25'}),token)
  const matches=listed.data?.items?.filter(x=>x.idtra===idtra) ?? []
  scope(listed.status===200 && matches.length===1 && /^[a-f0-9-]{36}$/i.test(matches[0]?.id),'QA case not visible')
  const id=matches[0].id
  const cargo=await request(path+'/'+id+'/cargo-detail/',token)
  scope(cargo.status===200 && ['DETAIL','LEGACY'].includes(cargo.data?.totalsSource) &&
    Array.isArray(cargo.data?.lines) && Array.isArray(cargo.data?.equipment) && Number.isInteger(cargo.data?.version),'Cargo contract not available')
  if(stagePermissions) {
    for(const stage of ['RESUMEN','TRANSITO','DESTINO','PANAMA','COSTA_RICA','REGIONAL']) {
      const projected=await request(path+'/'+id+'/cargo-detail/?stage='+stage,token)
      scope(projected.status===200 && projected.data?.canEdit===false && projected.data?.canConfirm===false &&
        projected.data.version===cargo.data.version &&
        JSON.stringify(projected.data.lines)===JSON.stringify(cargo.data.lines),'Cargo stage read-only/shared contract failed: '+stage)
    }
  }
  const denied=await request(path+'/'+id+'/cargo-detail/')
  scope([401,403].includes(denied.status),'Anonymous cargo read is not denied')
  const replay=await request(api+'/api/operations/realtime/events?take=10',token)
  scope(replay.status===200 && Array.isArray(replay.data),'Authenticated replay not available')
  await join(id,token)
  await join(id,token)
}
// Read-only: do not confirm or advance a real shared shipment from CI.
export async function verifyEntrepiso(token,request=json) {
  scope(Boolean(token),'Staging QA token required for reported case')
  const id='7ca50b63-8faa-497e-a867-6152533f8daa'
  const result=await request(api+'/api/operations/cases/'+id+'/cargo-detail/?stage=COORDINACION_ORIGEN',token)
  scope(result.status===200,'Reported case not accessible in staging (HTTP '+result.status+')')
  const row=result.data?.lines?.find(r=>r.line?.commercialDescription?.trim().toUpperCase()==='ENTREPISO')
  scope(row?.line?.quantity===2 && row.grossKg===2368 && row.volumeCbm===10.35 &&
    row.line.stackable===true,'Reported ENTREPISO measurements not present in staging')
  scope(row.line.size==null || [row.line.size.length,row.line.size.width,row.line.size.height,row.line.size.unit].some(v=>v==null||v===''),
    'Reported optional-dimension scenario no longer present')
}
async function main() {
  const manifest=JSON.parse(await readFile(new URL('../../release-manifest.json',import.meta.url),'utf8'))
  const confirmationPatch=manifest.releaseId==='DH-20261223-OPERATIONS-CARGO-CONFIRM-7302'
  const optionalDimensions=confirmationPatch || manifest.releaseId==='DH-20261223-OPERATIONS-OPTIONAL-DIMENSIONS-7298'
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
  await verifyCargo(process.env.DHOLE_IDTRA_QA_TOKEN,process.env.DHOLE_CARGO_QA_IDTRA,json,joinCase,optionalDimensions || ['DH-20261220-OPERATIONAL-EDIT-7223','DH-20261220-OPERATIONAL-REGRESSIONS-7224','DH-20261220-CARGO-PLANNING-7225'].includes(manifest.releaseId))
  if(confirmationPatch) {
    await verifyEntrepiso(process.env.DHOLE_IDTRA_QA_TOKEN)
    console.log('PASS: authenticated reported ENTREPISO case values read from staging; no business state changed')
  }
  console.log('PASS: authorized cargo read, denied anonymous read, replay and two WSS subscriptions; no case data modified')
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)
  main().catch(e=>{console.error('FAIL: '+e.message);process.exitCode=1})
