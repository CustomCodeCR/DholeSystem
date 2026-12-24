import {test} from 'node:test'
import assert from 'node:assert/strict'
import {verifyAnonymousDenial,verifyVersions,verifyDeploymentEvidence,verifyOperationsCi} from './verify_cargo_release.mjs'
test('anonymous cargo must deny access with no credential',async()=>{
  await verifyAnonymousDenial(async (...args)=>{assert.equal(args.length,1);return {status:401}})
  await assert.rejects(()=>verifyAnonymousDenial(async()=>({status:200})),/denied/)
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

test('exact Operations CI, deployment and successful PostgreSQL test step are mandatory',async()=>{
  const evidence={commit:'a'.repeat(40),ciRunId:123,deployRunId:456}
  const request=async url=> {
    if(url.endsWith('/jobs')) return {status:200,data:{jobs:[{name:'build-test',conclusion:'success',steps:[{name:'Test',conclusion:'success'}]}]}}
    return {status:200,data:{head_sha:evidence.commit,head_branch:'develop',event:'push',name:url.endsWith('/123')?'Dhole Operations Build and Test':'Deploy Dhole Operations - Staging',status:'completed',conclusion:'success'}}
  }
  await verifyOperationsCi(evidence,request)
  await assert.rejects(()=>verifyOperationsCi({...evidence,commit:'invalid'},request),/Missing/)
  await assert.rejects(()=>verifyOperationsCi(evidence,async url=>url.endsWith('/jobs')?{status:200,data:{jobs:[]}}:request(url)),/test job/)
  await assert.rejects(()=>verifyOperationsCi(evidence,async url=>url.endsWith('/456')?{status:200,data:{head_sha:'b'.repeat(40)}}:request(url)),/evidence failed/)
})
