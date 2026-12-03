import { stripTypeScriptTypes } from 'node:module'
import vm from 'node:vm'
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { randomUUID, randomBytes, pbkdf2Sync } from 'node:crypto'
import { writeFileSync, readFileSync, existsSync, unlinkSync } from 'node:fs'
import { setTimeout as sleep } from 'node:timers/promises'

// This one-off QA branch cannot run against production. No credentials are read
// from an existing user. Only random, zero-role disposable fixtures are touched.
const base = 'https://dhole-api.customcodecr.com'
const fixturePath = '.auth-profile-qa-fixtures.json'
const prefix = 'profileqa-'
const ids = execFileSync('docker', ['ps', '-q', '--filter', 'network=dhole-staging',
  '--filter', 'label=com.docker.compose.service=postgres'], {encoding:'utf8'}).trim().split(/\s+/).filter(Boolean)
assert.equal(ids.length, 1, 'Expected exactly one staging PostgreSQL container')
const pg = ids[0]
const project = execFileSync('docker', ['inspect', '--format',
  '{{ index .Config.Labels "com.docker.compose.project" }}', pg], {encoding:'utf8'}).trim()
assert.ok(project.toLowerCase().includes('staging'), 'Refusing non-staging database')
function sql(query) {
  try {
    return execFileSync('docker', ['exec','-i',pg,'sh','-c',
      'exec psql -X -qAt -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d dhole_auth'],
      {input:query,encoding:'utf8',stdio:['pipe','pipe','pipe'],timeout:15000}).trim()
  } catch { throw new Error('Staging fixture SQL failed; no SQL or credentials printed') }
}
function cleanup() {
  if (!existsSync(fixturePath)) return
  const fixtures = JSON.parse(readFileSync(fixturePath,'utf8'))
  assert.ok(fixtures.length === 2 && fixtures.every(u => /^[0-9a-f-]{36}$/.test(u.id) &&
    u.email === prefix + u.id + '@example.invalid'))
  const where = fixtures.map(u => "(id='" + u.id + "'::uuid AND email='" + u.email + "')").join(' OR ')
  sql('BEGIN; DELETE FROM auth."Sessions" WHERE user_id IN (SELECT id FROM auth."Users" WHERE ' + where +
      '); DELETE FROM auth."Users" WHERE ' + where + '; COMMIT;')
  assert.equal(sql('SELECT count(*) FROM auth."Users" WHERE ' + where), '0')
  unlinkSync(fixturePath)
  console.log('PASS: disposable fixtures removed')
}
if (process.argv.includes('--cleanup')) { cleanup(); process.exit(0) }
assert.equal(sql("SELECT to_regclass('auth.\"UserProfiles\"') IS NOT NULL"), 't', 'Profile migration missing')
const fixtures = [0,1].map(() => {
  const id = randomUUID(), email = prefix + id + '@example.invalid'
  const password = randomBytes(32).toString('hex'), salt = randomBytes(16)
  const hash = 'pbkdf2:100000:' + salt.toString('base64') + ':' +
    pbkdf2Sync(password, salt,100000,32,'sha256').toString('base64')
  return {id,email,password,hash}
})
writeFileSync(fixturePath, JSON.stringify(fixtures.map(({id,email})=>({id,email}))), {mode:0o600})
const sockets=[]
const rs=String.fromCharCode(30)
async function request(path, token, method='GET', body, type='application/json', status=200) {
  let response
  try {
    response = await fetch(base + path,{method,headers:{
      ...(token?{Authorization:'Bearer '+token}:{}),
      ...(body!==undefined?{'Content-Type':type}:{}),
      'Cache-Control':'no-store'}, body,signal:AbortSignal.timeout(15000)})
  } catch { throw new Error(method+' '+path+' transport failure') }
  assert.ok((Array.isArray(status)?status:[status]).includes(response.status),
    method+' '+path+' HTTP '+response.status)
  return response
}
async function login(u) {
  const result=await request('/api/auth/login',null,'POST',JSON.stringify({email:u.email,password:u.password}))
  const data=await result.json()
  assert.ok(typeof data.accessToken==='string' && data.accessToken.length>30,'No access token')
  return data.accessToken
}
const profile='/api/auth/profile/me'
const snapshot=async token => (await request(profile,token)).json()
const put=async(token,section,patch)=>request(profile+'/preferences/'+section,token,'PUT',JSON.stringify(patch),'application/json',204)
const png=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j1ioAAAAASUVORK5CYII=','base64')
async function connect(token) {
  let hub='/api/notifications/hub'
  let response=await request(hub+'/negotiate?negotiateVersion=1',token,'POST',undefined,'application/json',[200,404])
  if(response.status===404) {
    hub='/notifications/hub'
    response=await request(hub+'/negotiate?negotiateVersion=1',token,'POST')
  }
  const n=await response.json()
  const ticket=await (await request(hub+'/ticket',token,'POST')).json()
  assert.ok(n.connectionToken && ticket.ticket,'Missing SignalR negotiation or ticket')
  const url=new URL(base+hub);url.protocol='wss:';url.searchParams.set('id',n.connectionToken);url.searchParams.set('ticket',ticket.ticket)
  const ws=new WebSocket(url);sockets.push(ws)
  const events=[]
  await new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(new Error('SignalR handshake timeout')),10000)
    ws.addEventListener('open',()=>ws.send(JSON.stringify({protocol:'json',version:1})+rs))
    ws.addEventListener('error',()=>{clearTimeout(timer);reject(new Error('SignalR socket error'))},{once:true})
    ws.addEventListener('message',e=>{
      for(const frame of String(e.data).split(rs).filter(Boolean)) {
        let data;try{data=JSON.parse(frame)}catch{continue}
        if(data.type===undefined && !data.error){clearTimeout(timer);resolve()}
        if(data.type===1 && data.target?.toLowerCase()==='notificationreceived') events.push(data.arguments?.[0])
      }
    })
  })
  return {ws,events}
}

// Actual shared cache code, authenticated staging REST, browser storage and Vue adapters.
async function verifyCache(a,b,sa) {
  const local = new Map(), images = new Map()
  const localStorage = { getItem:k=>local.get(k)??null, setItem:(k,v)=>local.set(k,v) }
  const ClientBackgroundStorage = {get:async k=>images.get(k)??null,
    save:async record=>images.set(record.clientKey,record),remove:async k=>images.delete(k)}
  const compile = filename => stripTypeScriptTypes(readFileSync(new URL(filename,import.meta.url),'utf8')
    .replace(/^import[\s\S]*?from ['"][^'"]+['"]\s*\n/gm,'').replace(/\bexport\s+/g,''))
  const cache = compile('./qa-cache-source.ts'), sync = compile('./qa-sync-source.ts')
  const owner=fixtures[0].id, other=fixtures[1].id
  let metadataReads=0,imageReads=0,token=a,uid=owner
  const auth={userId:owner,sessionId:'one',isAuthenticated:true,isImpersonating:false}
  let theme={},rendered={},onUnmount=()=>{},watchCb=()=>{},window=new EventTarget()
  const ordinary={applyProfile(){},selectUser(){}}
  const branding={resetProfileAppearance(){rendered={}},applyProfileAppearance(t,b,blob){if(blob!==undefined)rendered.background=blob}}
  const ctx=vm.createContext({Blob,console,localStorage,ClientBackgroundStorage,window,CustomEvent,
    useAuthStore:()=>auth,useThemeStore:()=>({applyProfile(t){theme=t??{}}}),useLocale:()=>ordinary,
    useShortcutStore:()=>ordinary,useAvatarAppearanceStore:()=>ordinary,
    useAvatarMascotStore:()=>({...ordinary,photo:null,applyProfile(p,a,m){if(a!==undefined)rendered.avatar=a;if(m!==undefined)rendered.mascot=m}}),
    useBrandingStore:()=>branding,watch:(get,cb)=>{watchCb=cb;cb();return()=>{}},
    onMounted:cb=>cb(),onBeforeUnmount:cb=>{onUnmount=cb},
    blobDataUrl:async blob=>'data:'+blob.type+';base64,'+Buffer.from(await blob.arrayBuffer()).toString('base64'),
    currentProfileIdentity:()=>uid+':'+auth.sessionId,flushProfileQueue:async()=>{},profileEpoch:()=>0,
    profileHasPending:()=>false,profileWorkspace:{value:{}},queueProfileSection:()=>{},resetProfileQueue:()=>{},
    readUserProfile:async()=>{metadataReads++;return snapshot(token)},
    readProfileImage:async kind=>{imageReads++;return (await request(profile+'/images/'+kind,token)).blob()}
  })
  vm.runInContext(cache+'\n'+sync+'\nuseUserProfileSync(()=>true)',ctx)
  const wait=async predicate=>{for(let i=0;i<150;i++){if(predicate())return;await sleep(100)}throw Error('Cache QA timeout')}
  const key='dhole.auth.profile.v1:'+owner
  await wait(()=>local.has(key))
  assert.equal(metadataReads,1);assert.equal(imageReads,3)
  assert.equal(theme.primaryColor,'#008577');assert.ok(rendered.background instanceof Blob)
  assert.ok(rendered.avatar?.startsWith('data:image/png'));assert.ok(rendered.mascot?.startsWith('data:image/png'))
  assert.equal(images.size,3)
  onUnmount();auth.sessionId='two'
  vm.runInContext('useUserProfileSync(()=>true)',ctx)
  await wait(()=>rendered.background instanceof Blob && theme.primaryColor==='#008577')
  assert.equal(metadataReads,1,'warm cache must not fetch metadata');assert.equal(imageReads,3,'warm cache must not fetch images')
  window.dispatchEvent(new CustomEvent('dhole:notification:realtime-connected'))
  await wait(()=>metadataReads===2 && JSON.parse(local.get(key)).dirty===false)
  assert.equal(imageReads,3,'unchanged reconnect must not download images')
  const seen=sa.events.length
  await put(a,'theme',{primaryColor:'#2563eb'})
  await wait(()=>sa.events.slice(seen).some(e=>e?.notificationType==='system.user-profile.changed'))
  window.dispatchEvent(new CustomEvent('dhole:profile:changed'))
  await wait(()=>theme.primaryColor==='#2563eb' && JSON.parse(local.get(key)).dirty===false)
  assert.equal(imageReads,3,'preference change must not download images')
  uid=other;auth.userId=other;token=b;auth.sessionId='other';watchCb()
  await wait(()=>local.has('dhole.auth.profile.v1:'+other))
  assert.equal(theme.primaryColor,undefined);assert.equal(rendered.background,null)
  assert.ok(local.has(key),'owner cache retained but not applied to other account')
  onUnmount()
  console.log('PASS: identical ERP/Courier cache code, cold load, warm no-GET cache, reconnect, real owner invalidation, no unchanged image downloads, account isolation (storage/lifecycle adapters)')
}

try {
  const values=fixtures.map(u=>"( '"+u.id+"'::uuid,'"+prefix+u.id+"','"+u.email+
    "','Disposable staging profile QA','Internal','"+u.hash+"',true,false,0,0,now(),false,false)")
  sql('INSERT INTO auth."Users" (id,user_name,email,display_name,user_type,password_hash,is_active,is_locked,failed_login_attempts,token_version,created_at_utc,is_deleted,must_change_password) VALUES '+values.join(',')+';')
  const a=await login(fixtures[0]), b=await login(fixtures[1])
  await request(profile,null,'GET',undefined,'application/json',[401,403])
  assert.equal((await snapshot(a)).revision,0)
  assert.equal((await snapshot(b)).revision,0)
  const [sa,sb]=await Promise.all([connect(a),connect(b)])
  await put(a,'theme',{mode:'dark',primaryColor:'#008577',liquidBlur:20,textColors:{dark:'#eeeeee',light:'#222222'}})
  await put(a,'mascot',{name:'QA Blobatar',visible:true,movement:'fixed',accessories:['santa'],position:{x:0.4,y:0.5}})
  await put(a,'avatar',{automatic:false,expression:'happy'})
  await put(a,'locale',{locale:'en'})
  await put(a,'shortcuts',{shortcuts:[]})
  await put(a,'workspace',{sidebarCollapsed:true,splitRatio:45,dashboardRole:'pricing'})
  await put(a,'background',{overlayOpacity:0.35,fileName:'profile-qa.png'})
  for(const kind of ['avatar','mascot','background']){
    await request(profile+'/images/'+kind,a,'PUT',png,'image/png',204)
    const stored=Buffer.from(await (await request(profile+'/images/'+kind,a)).arrayBuffer())
    assert.deepEqual(stored,png,'Image mismatch')
    await request(profile+'/images/'+kind,b,'GET',undefined,'application/json',404)
  }
  await request(profile+'/images/avatar',a,'PUT','<svg/>','image/svg+xml',400)
  const saved=await snapshot(a)
  assert.equal(saved.preferences.theme.primaryColor,'#008577')
  assert.equal(saved.preferences.mascot.name,'QA Blobatar')
  assert.equal(saved.preferences.locale.locale,'en')
  assert.equal(saved.preferences.workspace.splitRatio,45)
  assert.equal(saved.hasAvatar,true);assert.equal(saved.hasMascot,true);assert.equal(saved.hasBackground,true)
  assert.equal((await snapshot(b)).revision,0)
  const start=Date.now()
  while(!sa.events.some(e=>e?.notificationType==='system.user-profile.changed' &&
    e?.userId?.toLowerCase()===fixtures[0].id) && Date.now()-start<30000) await sleep(400)
  assert.ok(sa.events.some(e=>e?.notificationType==='system.user-profile.changed' &&
    e?.userId?.toLowerCase()===fixtures[0].id),'Owner profile event not delivered')
  assert.ok(!sb.events.some(e=>e?.notificationType==='system.user-profile.changed'),'Profile event leaked to another user')
  console.log('PASS: authenticated profile REST, all three images, and private SignalR delivery')
  await verifyCache(a,b,sa)
  await put(a,'theme',{primaryColor:'#008577'})
  const renewed=await login(fixtures[0])
  const restored=await snapshot(renewed)
  assert.deepEqual(restored.preferences,saved.preferences)
  for(const kind of ['avatar','mascot','background']) {
    const restoredImage=Buffer.from(await (await request(profile+'/images/'+kind,renewed)).arrayBuffer())
    assert.deepEqual(restoredImage,png)
    await request(profile+'/images/'+kind,renewed,'DELETE',undefined,'application/json',204)
    await request(profile+'/images/'+kind,renewed,'GET',undefined,'application/json',404)
  }
  console.log('PASS: new authenticated session restored preferences and images; deletion confirmed')
} finally {
  for(const ws of sockets) try{ws.close()}catch{}
  cleanup()
}
