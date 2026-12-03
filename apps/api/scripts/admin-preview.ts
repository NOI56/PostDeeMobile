// Local fixture only: no databases, credentials, cloud services or real member records.
import express from 'express';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { registerAdminConsole } from '../src/modules/admin/adminRoutes.js';
import { activeTrial, createMemoryTrialAccessStore } from '../src/modules/admin/trialAccess.js';
import type { AdminDataSource, AdminMember, AdminView } from '../src/modules/admin/adminDataSource.js';
import type { AdminReportSummary } from '../src/modules/admin/adminUsageReport.js';
import { adminChannelResult } from '../src/modules/admin/adminDataSource.js';
import { createMemoryAdminAccountDeletionStore } from '../src/modules/admin/adminAccountDeletion.js';
import { createMemoryServiceIncidentStore } from '../src/modules/serviceStatus/serviceIncident.js';
import { createMemorySupportChatStore } from '../src/modules/supportChat/supportChat.js';
import { readSupportImage } from '../src/modules/supportChat/supportImage.js';
import type { SupportImageFiles } from '../src/modules/supportChat/supportImageFiles.js';
import { createMemorySupportBotSettingsStore } from '../src/modules/supportBot/supportBot.js';
import { createAdminCostExtension } from '../src/modules/admin/adminCostRoutes.js';
import { createMemoryCostSettingsStore, createMemoryCostUsageSource } from '../src/modules/admin/adminCostStore.js';
import type { CostUsageRow } from '../src/modules/admin/adminCosts.js';
import { createAdminRevenueExtension } from '../src/modules/admin/adminRevenueRoutes.js';
import { createMemoryRevenueSource } from '../src/modules/admin/adminRevenueStore.js';
import type { RevenueMember, RevenueSnapshot } from '../src/modules/admin/adminRevenue.js';
import { createAdminGrowthExtension } from '../src/modules/admin/adminGrowthRoutes.js';
import { createMemoryGrowthSource } from '../src/modules/admin/adminGrowthStore.js';
import { emptyGrowthSnapshot, type GrowthSnapshot } from '../src/modules/admin/adminGrowth.js';
import { createAdminHealthExtension } from '../src/modules/admin/adminHealthRoutes.js';
import { createMemoryHealthSource } from '../src/modules/admin/adminHealthStore.js';
import { emptyHealthSnapshot, type HealthSnapshot } from '../src/modules/admin/adminHealth.js';
import { createMemoryAdminActionLog } from '../src/modules/admin/adminActionLog.js';
import { createAdminNotesExtension } from '../src/modules/admin/adminNotesRoutes.js';
import { createMemoryAdminNotesStore } from '../src/modules/admin/adminNotesStore.js';
import { createAdminHistoryExtension } from '../src/modules/admin/adminHistoryRoutes.js';
import { createMemoryAdminHistoryReader } from '../src/modules/admin/adminHistoryStore.js';
import { createAdminDirectoryExtension } from '../src/modules/admin/adminDirectoryRoutes.js';
import { createMemoryDirectorySource } from '../src/modules/admin/adminDirectoryStore.js';
import { createAdminCapacityExtension } from '../src/modules/admin/adminCapacityRoutes.js';
import { createMemoryCapacitySettingsStore } from '../src/modules/capacity/capacitySettingsStore.js';
import { createMemorySalesCountsReader, createPlanSalesService } from '../src/modules/capacity/planSales.js';
import type { CapacityCheck, CapacityLevel, CapacityReportReader } from '../src/modules/capacity/capacityReport.js';
import { previewDirectoryRows } from './admin-preview-directory.js';

const app = express(); app.use(express.json({ limit: '16kb' }));
const viewer = process.argv.includes('--viewer'); const emptyTrials = process.argv.includes('--empty-trials');
const portArguments = process.argv.slice(2).filter(value => value === '--port' || value.startsWith('--port='));
const requestedPort = portArguments[0]?.slice('--port='.length);
if (portArguments.length > 1 || (requestedPort !== undefined && (!/^\d+$/.test(requestedPort) || Number(requestedPort) < 1024 || Number(requestedPort) > 65535))) {
  throw new Error('Use one --port=<integer> between 1024 and 65535 for the local fixture.');
}
const port = requestedPort === undefined ? (emptyTrials ? 4176 : 4174) + (viewer ? 1 : 0) : Number(requestedPort);
const trials = createMemoryTrialAccessStore();
const accountDeletions = createMemoryAdminAccountDeletionStore();
const support = createMemorySupportChatStore();
const maliQuestion = await support.postFromMember({ userId:'fixture-mali', id:randomUUID(), body:'โพสต์ลง TikTok เมื่อเช้าขึ้นว่าส่งไม่สำเร็จ ต้องทำยังไงคะ' });
await support.replyAsBot({ userId:'fixture-mali', id:randomUUID(), handoff:false, triggerMessageId:maliQuestion.id,
  body:'ตอนนี้ TikTok ไม่รับอัตราเฟรมของคลิปนี้ค่ะ ลองส่งออกไฟล์ใหม่ก่อนส่งอีกครั้ง ถ้ายังไม่ได้ กดขอคุยกับทีมงานได้เลยค่ะ' });
// Fixture only: the switch starts on so the Dot card and bubbles can be checked.
const supportBotSettings = createMemorySupportBotSettingsStore();
await supportBotSettings.set({ enabled:true, actorId:'fixture-owner' });
await support.postFromMember({ userId:'fixture-narin', id:randomUUID(), body:'ขอสอบถามเรื่องแพ็กเกจ Pro ครับ' });
// Fixture sticker and picture (app sticker art stands in for a member's screenshot).
await support.postFromMember({ userId:'fixture-narin', id:randomUUID(), body:'', attachment:{ kind:'STICKER', stickerId:'question' } });
const previewPictures = new Map<string, Buffer>();
const supportImages: SupportImageFiles = { save: async () => { throw new Error('The preview only shows pictures'); },
  read: async key => { const bytes = previewPictures.get(key); if (!bytes) throw new Error('Missing preview picture'); return bytes; },
  remove: async key => { previewPictures.delete(key); } };
const previewPicture = readSupportImage(await readFile(new URL('../../mobile/assets/images/support_stickers/hello.png', import.meta.url)));
const previewPictureId = randomUUID();
previewPictures.set(`uploads/fixture-narin/${previewPictureId}/support-image.png`, previewPicture.bytes);
await support.postFromMember({ userId:'fixture-narin', id:randomUUID(), body:'', attachment:{ kind:'IMAGE', image:{ id:previewPictureId,
  storageKey:`uploads/fixture-narin/${previewPictureId}/support-image.png`, contentType:previewPicture.contentType,
  sizeBytes:previewPicture.bytes.length, width:previewPicture.width, height:previewPicture.height, sha256:previewPicture.sha256 } } });
await support.requestTeam('fixture-narin');
// Fixture only: Narin always looks like typing, so the dots can be checked.
setInterval(() => { void support.setTyping({ userId:'fixture-narin', side:'MEMBER' }); }, 4000).unref();
await support.setTyping({ userId:'fixture-narin', side:'MEMBER' });
const time = new Date().toISOString();
const members: AdminMember[] = [
  { id:'fixture-mali',email:'mali@example.com',displayName:'Mali S.',paidPlan:'BASIC',createdAt:time,updatedAt:time,postCount:12,channelCount:2 },
  { id:'fixture-narin',email:'narin@example.com',displayName:'Narin P.',paidPlan:'STARTER',createdAt:time,updatedAt:time,postCount:28,channelCount:3 },
  { id:'fixture-ploy',email:'ploy@example.com',displayName:'Ploy K.',paidPlan:'PRO',createdAt:time,updatedAt:time,postCount:43,channelCount:4 }
];
if (!emptyTrials) await trials.mutate({ requestId:randomUUID(),actorId:'fixture-owner',userId:'fixture-mali',action:'GRANT',plan:'PRO',days:7,reason:'ข้อมูลจำลองสำหรับตรวจหน้าจอ',expectedVersion:0 });
const member = async (id: string): Promise<AdminMember | null> => { const found=members.find(r=>r.id===id);const asOf=new Date();return found ? {...found,trial:await trials.find(id),monthKey:time.slice(0,7),postUnits:0,quotaPostUnits:0,refundedPostUnits:0,captionRequests:0,editMinutes:0,
  asOf:asOf.toISOString(),window:{from:asOf.toISOString().slice(0,7)+'-01T00:00:00.000Z',until:asOf.toISOString(),timezone:'UTC'}} : null; };
const data: AdminDataSource = { member, view: async (view: AdminView, options) => {
  const asOf=new Date();const window={from:options.from?.toISOString()??null,until:new Date(Math.min(asOf.getTime(),options.until?.getTime()??Infinity)).toISOString(),timezone:'UTC' as const};
  const people=await Promise.all(members.map(r=>member(r.id))).then(rows=>rows.filter((r):r is AdminMember=>!!r));
  const filtered=people.filter(r=>`${r.email} ${r.displayName}`.toLowerCase().includes(options.query.toLowerCase()));
  const ids=new Set(filtered.map(r=>r.id));
  const rows = view==='overview' ? [{label:'สมาชิกทั้งหมด',value:people.length},{label:'แพ็กเกจที่ซื้อยังใช้งานได้',value:2},
    {label:'สิทธิ์ทดลองที่ใช้งานอยู่',value:people.filter(r=>activeTrial(r.trial??null)).length},{label:'โพสต์ · ส่งถึงช่องทางแล้ว',value:2},{label:'โพสต์ · ส่งไม่สำเร็จ',value:1}]
    : view==='members' ? filtered
    : view==='trials' ? filtered.filter(r=>r.trial).map(r=>({...r,trialStatus:activeTrial(r.trial??null)?'ACTIVE':r.trial?.revokedAt?'REVOKED':'EXPIRED'}))
    : view==='audit' ? (await trials.history()).filter(r=>ids.has(r.userId)).map(r=>({...r,email:members.find(m=>m.id===r.userId)?.email}))
    : view==='deletions' ? (await accountDeletions.history()).filter(r=>!options.query||r.userId===options.query)
    : view==='reports' ? filtered.filter(r=>options.reportScope==='ALL_ACCOUNTS'||r.trial).map(r=>{
      const i=members.findIndex(found=>found.id===r.id);const latest=options.reportScope!=='ALL_ACCOUNTS';
      const usageFrom=latest?new Date(Math.max(Date.parse(r.trial!.startsAt),options.from?.getTime()??-Infinity)).toISOString():window.from;
      const usageUntil=latest?new Date(Math.min(Date.parse(window.until),Date.parse(r.trial!.expiresAt),r.trial!.revokedAt?Date.parse(r.trial!.revokedAt):Infinity)).toISOString():window.until;
      const included=(!usageFrom||Date.parse(time)>=Date.parse(usageFrom))&&Date.parse(time)<Date.parse(usageUntil);
      return {userId:r.id,email:r.email,plan:r.trial?.plan??null,startsAt:r.trial?.startsAt??null,expiresAt:r.trial?.expiresAt??null,revokedAt:r.trial?.revokedAt??null,usageFrom,usageUntil,
        captionRequests:included?i:0,editMinutes:included?i*2:0,quotaPostUnits:included?i+4:0,refundedPostUnits:included&&i%3===0?1:0,postUnits:included?i+3:0,livePostUnits:included?i+1:0,draftPostUnits:included?1:0,otherDeliveredPostUnits:0,failedPostUnits:included?1:0,pendingPostUnits:0,estimatedUsd:null,purchasedPlanNow:r.paidPlan};})
    : view==='channels' ? filtered.map((r,i)=>({id:`connection-${i}`,email:r.email,platform:i%2?'YOUTUBE_SHORTS':'TIKTOK',displayName:r.displayName,connectedAt:time,status:'ข้อมูลตัวอย่าง · ไม่ได้เชื่อมบัญชีจริง'}))
    : people.flatMap((r,i)=>{
      const result=[{platform:'TIKTOK',status:'PUBLISHED',deliveryOutcome:'DRAFT'},
        {platform:'YOUTUBE_SHORTS',status:'PUBLISHED',deliveryOutcome:'LIVE'},
        {platform:'TIKTOK',status:'FAILED',deliveryOutcome:null}][i];
      return ids.has(r.id)?[{id:`post-${i}`,email:r.email,caption:'ตัวอย่างโพสต์สำหรับตรวจหน้าผู้ดูแล',...result,channels:adminChannelResult(result),createdAt:time,scheduledAt:null,help:result.status==='FAILED'?'ตัวอย่าง: ตรวจบนช่องทางก่อนส่งซ้ำ':''}]:[];
    })
        .filter(r=>(!options.status||r.status===options.status)&&(!options.platform||r.platform===options.platform));
  const sum=(key:string)=>rows.reduce((total,row)=>total+Number((row as Record<string,unknown>)[key]??0),0);
  const summary:AdminReportSummary|undefined=view==='reports'?{memberCount:rows.length,captionRequests:sum('captionRequests'),editMinutes:sum('editMinutes'),quotaPostUnits:sum('quotaPostUnits'),refundedPostUnits:sum('refundedPostUnits'),postUnits:sum('postUnits'),
    livePostUnits:sum('livePostUnits'),draftPostUnits:sum('draftPostUnits'),otherDeliveredPostUnits:sum('otherDeliveredPostUnits'),failedPostUnits:sum('failedPostUnits'),pendingPostUnits:sum('pendingPostUnits'),estimatedUsd:null}:undefined;
  return { rows, total:rows.length,asOf:asOf.toISOString(),window,...(view==='reports'?{reportScope:options.reportScope??'LATEST_TRIAL',summary}:{}), note:view==='reports'?'รายงานจำลอง ไม่มีค่าใช้จ่ายจริง':view==='overview'||view==='posts'?'ส่งถึงช่องทางแล้วรวมการส่งเป็นร่างด้วย · ข้อมูลตัวอย่าง ไม่ได้โพสต์จริง':undefined };
} };
// Cost page fixture: invented usage for the three sample members plus nine more, every plan
// represented; settings start unsaved (starting values). fixture-fah (PRO) costs more than
// they pay once amounts are typed in. No real member, bill or provider data.
const GB=1024**3;
const costRow=(id:string,displayName:string|null,plan:CostUsageRow['plan'],usage:Partial<CostUsageRow>={}):CostUsageRow=>({userId:`fixture-${id}`,email:`${id}@example.com`,displayName,plan,active:false,
  groups:0,extraSets:0,captionCredits:0,freeDeliveries:0,paidDeliveries:0,uploadBytes:0,botReplies:0,...usage});
const costRows:CostUsageRow[]=[
  costRow('mali','Mali S.','BASIC',{active:true,captionCredits:6,freeDeliveries:14,uploadBytes:Math.round(1.2*GB),botReplies:3}),
  costRow('narin','Narin P.','STARTER',{active:true,groups:2,extraSets:1,captionCredits:38,paidDeliveries:22,uploadBytes:Math.round(3.5*GB),botReplies:1}),
  costRow('ploy','Ploy K.','PRO',{active:true,groups:3,captionCredits:64,paidDeliveries:41,uploadBytes:6*GB}),
  costRow('anong','Anong T.','BASIC',{active:true,captionCredits:2,freeDeliveries:5,uploadBytes:Math.round(0.3*GB)}),
  costRow('boon',null,'BASIC'),
  costRow('chai','Chai W.','BASIC',{active:true,captionCredits:10,freeDeliveries:31,uploadBytes:Math.round(2.1*GB),botReplies:5}),
  costRow('dao','Dao R.','STARTER',{active:true,groups:1,captionCredits:12,paidDeliveries:9,uploadBytes:Math.round(0.8*GB)}),
  costRow('ekkachai','Ekkachai J.','STARTER',{groups:1}),
  costRow('fah','Fah N.','PRO',{active:true,groups:4,extraSets:2,captionCredits:120,paidDeliveries:88,uploadBytes:14*GB,botReplies:2}),
  costRow('gun','Gun S.','PRO',{active:true,groups:2,captionCredits:20,paidDeliveries:15,uploadBytes:Math.round(1.5*GB)}),
  costRow('hathai','Hathai L.','BUSINESS',{active:true,groups:6,extraSets:4,captionCredits:210,paidDeliveries:160,uploadBytes:22*GB}),
  costRow('itt','Itt M.','BUSINESS',{active:true,groups:3,captionCredits:40,paidDeliveries:30,uploadBytes:5*GB})
];
// Revenue, growth and health fixtures: invented figures that go through the real routes and
// arithmetic. The revenue page shares the cost page's settings store, so prices typed on the
// cost page show up here. Times are placed around the moment of each request.
const costSettings=createMemoryCostSettingsStore();
const HOUR=3_600_000;const DAY=24*HOUR;
const revenueFixture=(asOf:Date):RevenueSnapshot=>{
  const at=(ms:number)=>new Date(asOf.getTime()+ms).toISOString();
  const person=(id:string,displayName:string|null,plan:RevenueMember['plan'],ms:number):RevenueMember=>({userId:`fixture-${id}`,email:`${id}@example.com`,displayName,plan,at:at(ms)});
  return {asOf:asOf.toISOString(),members:12,paying:{STARTER:3,PRO:3,BUSINESS:2},
    dueIn7Days:{STARTER:1,PRO:1,BUSINESS:1},dueIn30Days:{STARTER:3,PRO:2,BUSINESS:2},
    dueSoon:[person('narin','Narin P.','STARTER',20*HOUR),person('ploy','Ploy K.','PRO',3*DAY),person('itt','Itt M.','BUSINESS',6*DAY)],
    lapsed30Days:{STARTER:1,PRO:1,BUSINESS:0},
    lapsedRecently:[person('chai','Chai W.','PRO',-2*DAY),person('boon',null,'STARTER',-19*DAY)],
    extraSets:{active:[{boughtSets:1,members:1},{boughtSets:2,members:1},{boughtSets:4,members:1}],billingIssue:1,notRenewing:1,expired30Days:1},
    trials:{activeNow:{STARTER:0,PRO:1,BUSINESS:0},activeNowPaying:0,ended30Days:4,ended30DaysPaying:1,endedEver:9,endedEverPaying:3}};
};
const growthFixture=(input:{asOf:Date;days:30|90}):GrowthSnapshot=>{
  const empty=emptyGrowthSnapshot(input);
  // A fixed wave, so the charts keep their shape between reloads.
  const wave=(index:number,base:number,swing:number)=>Math.max(0,Math.round(base+swing*Math.sin(index/2.3)+(index%7===5?swing:0)));
  const total=empty.series.length;
  return {...empty,
    totals:{signedUp:214,ageConfirmed:201,connected:148,posted:117,delivered:104,paying:8,onTrial:1},
    signups:{last7:19,previous7:14,last30:63,previous30:48},
    active:{last24Hours:37,last7Days:96,last30Days:151,tracked:188},
    series:empty.series.map((day,i)=>({...day,signups:wave(i,2,2),posts:wave(i+3,14,8),deliveries:i===total-9?0:wave(i+5,31,17),captions:wave(i+1,9,6)})),
    cohort:input.days===30?{signedUp:63,ageConfirmed:58,connected:39,posted:27,delivered:23,paying:2}
      :{signedUp:139,ageConfirmed:130,connected:94,posted:71,delivered:62,paying:5},
    weeks:empty.weeks.map((week,i)=>({...week,signedUp:9+((i*5)%8),activeLast7Days:3+((i*3)%5)+(i>5?4:0),posted:2+(i%4),paying:i%3===0?1:0})),
    plans:{BASIC:206,STARTER:3,PRO:3,BUSINESS:2},
    channels:[{platform:'TIKTOK',connections:141,members:133},{platform:'YOUTUBE_SHORTS',connections:97,members:95},
      {platform:'INSTAGRAM_REELS',connections:82,members:80},{platform:'FACEBOOK_REELS',connections:64,members:63},{platform:'THREADS',connections:6,members:5}],
    devices:[{platform:null,members:119},{platform:'android',members:21},{platform:'ios',members:4}],
    languages:[{language:'th',members:118},{language:'en',members:14},{language:'vi',members:7},{language:'tl',members:3},{language:null,members:2}],
    membersWithDevice:144};
};
const healthFixture=(asOf:Date):HealthSnapshot=>{
  const ago=(ms:number)=>new Date(asOf.getTime()-ms).toISOString();
  const who=(id:string|null)=>id?{userId:`fixture-${id}`,email:`${id}@example.com`}:{userId:null,email:null};
  return {...emptyHealthSnapshot(asOf),
    scheduled:{count:2,items:[{at:ago(26*60_000),...who('narin'),platforms:['TIKTOK','YOUTUBE_SHORTS']},{at:ago(14*60_000),...who('ploy'),platforms:['INSTAGRAM_REELS']}]},
    retrying:{count:1,items:[{at:ago(50*60_000),...who('mali'),platforms:['FACEBOOK_REELS'],attempts:4}]},
    support:{count:1,items:[{at:ago(15*HOUR),...who('narin')}]},
    media:{count:2,items:[{at:ago(4*DAY),...who('ploy'),source:'POST',platforms:['TIKTOK']},{at:ago(30*HOUR),...who(null),source:'CANCELLED_POST',platforms:[]}]},
    providerDeletes:{count:1,oldest:ago(3*HOUR)},
    deliveries:[{platform:'TIKTOK',published24h:38,failed24h:5,published7d:251,failed7d:19},
      {platform:'YOUTUBE_SHORTS',published24h:22,failed24h:1,published7d:160,failed7d:6},
      {platform:'INSTAGRAM_REELS',published24h:17,failed24h:2,published7d:122,failed7d:9},
      {platform:'FACEBOOK_REELS',published24h:9,failed24h:0,published7d:74,failed7d:2},
      {platform:'THREADS',published24h:0,failed24h:0,published7d:3,failed7d:0}],
    failedMessages24h:[...Array<string>(4).fill('TikTok did not accept this post. Check the TikTok account and the video before trying again.'),
      ...Array<string>(2).fill('Instagram did not accept this post. Check the Instagram account and the video before trying again.'),
      'SOCIAL_ACCOUNT_RECONNECT_REQUIRED',null],
    groupCleanup7d:{warned:3,removed:1},statsCheckedAt:ago(40*60_000),uploads24h:{completed:91,total:97}};
};
// Notes and history fixture: invented notes and admin actions spread over the last days. Actions
// made in the preview (notes, notices, Dot switch, cost saves, trials, deletions) join the history.
let fixtureAt:Date|null=null;const fixtureNow=()=>fixtureAt??new Date();
const actionLog=createMemoryAdminActionLog({now:fixtureNow});
const notesStore=createMemoryAdminNotesStore({now:fixtureNow,actionLog});
const fixtureNote=async(hoursAgo:number,userId:string,authorId:string,body:string)=>{fixtureAt=new Date(Date.now()-hoursAgo*HOUR);
  await notesStore.add({id:randomUUID(),userId,authorId,body});fixtureAt=null;};
const fixtureAction=async(hoursAgo:number,entry:Parameters<typeof actionLog.record>[0])=>{fixtureAt=new Date(Date.now()-hoursAgo*HOUR);
  await actionLog.record(entry);fixtureAt=null;};
const fixtureIncident=randomUUID();
await fixtureAction(72,{actorId:'fixture-owner',kind:'COST_SETTINGS_SAVE',detail:{version:1}});
await fixtureAction(50,{actorId:'fixture-owner',kind:'INCIDENT_CREATE',detail:{incidentId:fixtureIncident,title:'TikTok ส่งโพสต์ช้า',stage:'INVESTIGATING',platforms:['TIKTOK']}});
await fixtureAction(46,{actorId:'fixture-owner',kind:'INCIDENT_RESOLVE',detail:{incidentId:fixtureIncident,title:'TikTok ส่งโพสต์ช้า',stage:'RESOLVED',platforms:['TIKTOK']}});
await fixtureNote(30,'fixture-mali','fixture-owner','ลูกค้าแจ้งว่าโพสต์ TikTok ไม่ขึ้น แนะนำให้ส่งออกไฟล์ใหม่แล้ว');
await fixtureAction(26,{actorId:'fixture-owner',kind:'STORE_PAGE_UNPUBLISH',targetUserId:'fixture-ploy',detail:{slug:'ploy-shop',reason:'มีผู้แจ้งว่าลิงก์ในหน้าร้านหลอกลวง'}});
await fixtureNote(20,'fixture-narin','fixture-viewer','สนใจแพ็กเกจ Pro รอทีมงานติดต่อกลับ');
await fixtureAction(8,{actorId:'fixture-owner',kind:'SUPPORT_BOT_SWITCH',detail:{enabled:true}});
await fixtureNote(5,'fixture-mali','fixture-viewer','โทรคุยแล้ว ลูกค้าสะดวกช่วงเย็น');
await fixtureAction(3,{actorId:'fixture-owner',kind:'MEMBER_EXPORT',detail:{rows:2,filters:{plan:'STARTER'}}});
await fixtureNote(1,'fixture-mali','fixture-owner','สรุปการคุย:\n- ส่งคลิปใหม่แล้วโพสต์ได้\n- ขอให้ติดตามอีกครั้งสัปดาห์หน้า');
// Capacity and sales fixture: invented paying members and capacity numbers, measured against the
// alert levels saved in this preview (memory only), so a save changes the levels shown.
const capacitySettings=createMemoryCapacitySettingsStore();
const salesCounts={paying:{STARTER:3,PRO:3,BUSINESS:2},trials:{STARTER:0,PRO:1,BUSINESS:0}};
const planSales=createPlanSalesService({settings:capacitySettings,readCounts:createMemorySalesCountsReader(salesCounts)});
const readCapacityReport:CapacityReportReader=async at=>{
  const {settings:{alerts,sales}}=await capacitySettings.read();
  const level=(value:number,watch:number|null,problem:number|null):CapacityLevel=>problem!==null&&value>=problem?'PROBLEM':watch!==null&&value>=watch?'WATCH':'OK';
  const share=(whole:number,percent:number)=>Math.ceil(whole*percent/100);
  const posts=(id:string,platform:string,provider:'PAID'|'FREE'|null,value:number,watch:number,problem:number|null):CapacityCheck=>
    ({id,kind:'POSTS',platform,provider,plan:null,value,attempts:null,watchAt:watch,problemAt:problem,level:level(value,watch,problem),lastSentLevel:null,lastSentAt:null});
  const checks:CapacityCheck[]=[
    {...posts('posts:YOUTUBE_SHORTS:PAID','YOUTUBE_SHORTS','PAID',214,alerts.youtubePaid.watch,alerts.youtubePaid.problem)},
    {...posts('posts:YOUTUBE_SHORTS:FREE','YOUTUBE_SHORTS','FREE',4,share(alerts.youtubeFree.dailyCap,alerts.youtubeFree.watchPercent),alerts.youtubeFree.dailyCap),
      lastSentLevel:'WATCH',lastSentAt:new Date(at.getTime()-5*HOUR).toISOString()},
    {...posts('credits:FREE','',null,11,share(alerts.freeCredits.monthlyCredits,alerts.freeCredits.watchPercent),alerts.freeCredits.monthlyCredits),kind:'FREE_CREDITS',platform:null,provider:'FREE'},
    ...([['TIKTOK',38],['INSTAGRAM_REELS',17],['FACEBOOK_REELS',9],['THREADS',0]] as const).map(([platform,value])=>
      posts(`posts:${platform}`,platform,null,value,alerts.otherChannels.watch,alerts.otherChannels.problem)),
    {...posts('failures:TIKTOK','TIKTOK',null,5,alerts.failures.watchCount,alerts.failures.problemCount),kind:'FAILURES',attempts:43,
      level:5>=alerts.failures.problemCount&&5/43*100>=alerts.failures.problemPercent?'PROBLEM':5>=alerts.failures.watchCount&&5/43*100>=alerts.failures.watchPercent?'WATCH':'OK'},
    {...posts('limitFailure:THREADS','THREADS',null,1,1,null),kind:'LIMIT_FAILURE',level:'WATCH'},
    ...(['STARTER','PRO','BUSINESS'] as const).flatMap(plan=>{const {mode,cap}=sales[plan];if(mode!=='CAPPED'||cap===null)return [];
      const watch=share(cap,alerts.planCapWatchPercent);const value=salesCounts.paying[plan];
      return [{...posts(`planCap:${plan}`,'',null,value,watch,cap),kind:'PLAN_CAP' as const,platform:null,plan}];})];
  return {checkedAt:at.toISOString(),windowHours:24,checks};
};
const historyReader=createMemoryAdminHistoryReader({trials,accountDeletions,actionLog,members:member});
const previewToken = viewer ? 'fixture-viewer' : 'fixture-owner';
registerAdminConsole(app,{config:{origin:`http://127.0.0.1:${port}`,environment:'LOCAL',ownerUids:['fixture-owner'],viewerUids:['fixture-viewer'],
  firebaseWeb:{apiKey:'fixture',authDomain:'fixture.firebaseapp.com',projectId:'fixture',appId:'fixture'}},data,trials,testOnly:true,testPreviewToken:previewToken,
  incidents:createMemoryServiceIncidentStore(),support,supportImages,notifySupportReply:async()=>undefined,actionLog,
  supportBot:{ provider:'mock', settings:supportBotSettings },
  // Fixture Sentry signal; no Sentry request is made.
  signals:{ read: async () => ({ configured:true, checkedAt:new Date().toISOString(), failed:false,
    signals:[{ key:'publish-tiktok', label:'การส่งโพสต์ไป TikTok', platform:'TIKTOK', lastSeen:new Date().toISOString(),
      issues:[{ shortId:'POSTDEE-API-12', title:'Error: TikTok publish request timed out', permalink:'https://example.sentry.io/issues/12/',
        lastSeen:new Date().toISOString(), count:7 }] }] }) },
  // Fixture deletion only removes the in-memory sample member.
  extensions:[createAdminCostExtension({ settings:costSettings, usage:createMemoryCostUsageSource(costRows), recordAction:entry=>actionLog.record(entry) }),
    createAdminRevenueExtension({ settings:costSettings, source:createMemoryRevenueSource(revenueFixture) }),
    createAdminGrowthExtension({ source:createMemoryGrowthSource(growthFixture) }),
    createAdminHealthExtension({ source:createMemoryHealthSource(healthFixture), readCapacityReport }),
    createAdminCapacityExtension({ settings:capacitySettings, planSales, readReport:readCapacityReport, recordAction:entry=>actionLog.record(entry) }),
    createAdminNotesExtension({ store:notesStore }),
    createAdminHistoryExtension({ reader:historyReader }),
    // Advanced member search over 14 invented members; the note count follows the notes made in this preview.
    createAdminDirectoryExtension({ source:createMemoryDirectorySource(asOf=>previewDirectoryRows(asOf).map(row=>({...row,noteCount:notesStore.count(row.id)}))),
      recordAction:entry=>actionLog.record(entry) })
  ],
  accountDeletions,deleteAccount:async userId=>{const index=members.findIndex(r=>r.id===userId);if(index>=0)members.splice(index,1);return {status:200,body:{status:'ok'}};},
  authenticate:(req,res,next)=>{const id=req.get('authorization')?.replace('Bearer ','');
    if(!['fixture-owner','fixture-viewer'].includes(id??'')){res.sendStatus(401);return;}
    res.locals.authUser={id,provider:'firebase',email:`${id}@example.com`,authenticatedAtSeconds:Date.now()/1000};next();}});
const server=app.listen(port,'127.0.0.1');
server.once('listening',()=>process.stdout.write(`LOCAL fixture admin: http://127.0.0.1:${port}/admin\n`));
server.once('error',error=>{process.stderr.write(`Local fixture could not listen on 127.0.0.1:${port}: ${error.message}\n`);process.exitCode=1;});
