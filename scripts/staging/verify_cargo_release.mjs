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
  const r=await fetch(url,{method,redirect:'error',signal:AbortSignal.timeout(15000),
    headers:{'Cache-Control':'no-store',...(token?{Authorization:'Bearer '+token}:{})}})
  return {status:r.status,data:r.ok?await r.json():null}
}
export async function verifyVersions(versions,request=json) {
  const front=await request(web+'/version.json')
  scope(front.status===200 && front.data?.version===versions.DholeWeb && front.data?.channel==='staging','Web version/channel not ready')
  for(const [service,component] of Object.entries(services)) {
    const result=await request(api+'/api/health/'+service)
    scope(result.status===200 && result.data?.version===versions[component] &&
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
export async function verifyCargo(token,idtra,request=json,join=joinCase) {
  scope(Boolean(token) && /^IDTRA\d+$/.test(idtra||''),'Staging QA token and test IDTRA required')
  const path=api+'/api/operations/cases'
  const listed=await request(path+'?'+new URLSearchParams({q:idtra,page:'1',pageSize:'25'}),token)
  const matches=listed.data?.items?.filter(x=>x.idtra===idtra) ?? []
  scope(listed.status===200 && matches.length===1 && /^[a-f0-9-]{36}$/i.test(matches[0]?.id),'QA case not visible')
  const id=matches[0].id
  const cargo=await request(path+'/'+id+'/cargo-detail/',token)
  scope(cargo.status===200 && ['DETAIL','LEGACY'].includes(cargo.data?.totalsSource) &&
    Array.isArray(cargo.data?.lines) && Array.isArray(cargo.data?.equipment) && Number.isInteger(cargo.data?.version),'Cargo contract not available')
  const denied=await request(path+'/'+id+'/cargo-detail/')
  scope([401,403].includes(denied.status),'Anonymous cargo read is not denied')
  const replay=await request(api+'/api/operations/realtime/events?take=10',token)
  scope(replay.status===200 && Array.isArray(replay.data),'Authenticated replay not available')
  await join(id,token)
  await join(id,token)
}
async function main() {
  const manifest=JSON.parse(await readFile(new URL('../../release-manifest.json',import.meta.url),'utf8'))
  if(manifest.releaseId!=='DH-20261220-CARGO-DETAIL-7220') return
  const versions=Object.fromEntries(manifest.components.map(c=>[c.component,c.version]))
  let last
  for(let attempt=0;attempt<30;attempt++) {
    try {await verifyVersions(versions); last=null; break}
    catch(error) { last=error; console.log('Waiting for coordinated staging versions: '+error.message); await new Promise(r=>setTimeout(r,30000)) }
  }
  if(last) throw last
  console.log('PASS: public staging versions and health')
  await verifyCargo(process.env.DHOLE_IDTRA_QA_TOKEN,process.env.DHOLE_CARGO_QA_IDTRA)
  console.log('PASS: authorized cargo read, denied anonymous read, replay and two WSS subscriptions; no case data modified')
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)
  main().catch(e=>{console.error('FAIL: '+e.message);process.exitCode=1})
