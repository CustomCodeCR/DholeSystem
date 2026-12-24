import {test} from 'node:test'
import assert from 'node:assert/strict'
import {verifyCargo,verifyVersions,verifyDeploymentEvidence,verifyEntrepiso} from './verify_cargo_release.mjs'
const uuid='eefa427d-d2f1-49c8-898a-02e9d3cd3791'
test('read-only cargo gate requires actual token, exact case, denial, replay and both hub joins',async()=>{
  let joins=0
  const request=async (url,token)=>{
    if(url.includes('?q=')) return {status:200,data:{items:[{idtra:'IDTRA123',id:uuid}]}}
    if(url.endsWith('cargo-detail/')) return token?{status:200,data:{totalsSource:'LEGACY',version:1,lines:[],equipment:[]}}:{status:401}
    return {status:200,data:[]}
  }
  await verifyCargo('qa','IDTRA123',request,async(id)=>{assert.equal(id,uuid);joins++})
  assert.equal(joins,2)
  await assert.rejects(()=>verifyCargo(undefined,'IDTRA123',request),/token/)
  await assert.rejects(()=>verifyCargo('qa','IDTRA999',request),/case/)
  await assert.rejects(()=>verifyCargo('qa','IDTRA123',async(url,token)=>url.endsWith('cargo-detail/')&&!token?{status:200}:request(url,token)),/denied/)
})
test('coordinated release checks each actual service version rather than just health',async()=>{
  const versions=Object.fromEntries(['DholeWeb','DholeApiGateway','DholeAuthService','DholeConfigService','DholeOperationsService','DholePricingService','DholeStorageService'].map(n=>[n,'1.2.3']))
  const request=async url=>({status:200,data:{version:'1.2.3',channel:'staging',status:'Healthy'}})
  await verifyVersions(versions,request)
  await assert.rejects(()=>verifyVersions(versions,async url=>url.endsWith('/pricing')?{status:200,data:{version:'1.2.2',status:'Healthy'}}:request(url)),/pricing/)
})

test('legacy health without version is accepted only for named legacy services and exact deployed commit evidence is required',async()=>{
  const names=['DholeAuthService','DholeConfigService','DholePricingService','DholeStorageService']
  const components=names.map((component,i)=>({component,repository:'CustomCodeCR/'+component,developMergeSha:'a'.repeat(40),stagingRunId:i+1}))
  const request=async()=>({status:200,data:{head_sha:'a'.repeat(40),head_branch:'develop',event:'push',status:'completed',conclusion:'success',name:'Deploy Dhole Service - Staging'}})
  await verifyDeploymentEvidence(components,request)
  await assert.rejects(()=>verifyDeploymentEvidence(components,async()=>({status:200,data:{head_sha:'b'.repeat(40)}})),/evidence/)
  const versions=Object.fromEntries([...names,'DholeWeb','DholeApiGateway','DholeOperationsService'].map(n=>[n,'1.2.3']))
  const health=async url=>({status:200,data:{version:'1.2.3',channel:'staging',status:'Healthy'}})
  await verifyVersions(versions,async url=>url.endsWith('/pricing')?{status:200,data:{service:'DholePricingService',status:'Healthy'}}:health(url))
  await assert.rejects(()=>verifyVersions(versions,async url=>url.endsWith('/operations')?{status:200,data:{status:'Healthy'}}:health(url)),/operations/)
})

test('7223 requires the same cargo records and read-only permissions in non-editing stages',async()=>{
  const read={totalsSource:'DETAIL',version:2,lines:[{line:{id:uuid}}],equipment:[],canEdit:false,canConfirm:false}
  let stages=0
  const request=async(url,token)=>{
    if(url.includes('?q=')) return {status:200,data:{items:[{idtra:'IDTRA123',id:uuid}]}}
    if(url.includes('?stage=')) {stages++;return {status:200,data:read}}
    if(url.endsWith('cargo-detail/')) return token?{status:200,data:read}:{status:401}
    return {status:200,data:[]}
  }
  await verifyCargo('qa','IDTRA123',request,async()=>{},true)
  assert.equal(stages,6)
  await assert.rejects(()=>verifyCargo('qa','IDTRA123',async(url,token)=>url.endsWith('?stage=TRANSITO')?{status:200,data:{...read,canEdit:true}}:request(url,token),async()=>{},true),/TRANSITO/)
})

test('optional-dimensions release requires exact Web and Operations health/version without unrelated component deployments',async()=>{
  const versions={DholeWeb:'7.29.8',DholeOperationsService:'1.28.6'}
  const request=async url=>{
    if(url.includes('/version.json')) return {status:200,data:{version:'7.29.8',channel:'staging'}}
    assert.ok(url.endsWith('/operations'))
    return {status:200,data:{version:'1.28.6',status:'Ready'}}
  }
  await verifyVersions(versions,request,['operations'])
  await assert.rejects(()=>verifyVersions(versions,async url=>url.endsWith('/operations')?{status:200,data:{version:'1.28.5',status:'Ready'}}:request(url),['operations']),/operations/)
})

test('actual case gate checks ENTREPISO values without mutation',async()=>{
  const request=async(url,token)=>{
    assert.ok(url.includes('7ca50b63-8faa-497e-a867-6152533f8daa/cargo-detail/?stage=COORDINACION_ORIGEN'))
    assert.equal(token,'qa')
    return {status:200,data:{lines:[{line:{commercialDescription:'ENTREPISO',quantity:2,stackable:true,size:null},grossKg:2368,volumeCbm:10.35}]}}
  }
  await verifyEntrepiso('qa',request)
  await assert.rejects(()=>verifyEntrepiso('qa',async()=>({status:404})),/not accessible/)
})
