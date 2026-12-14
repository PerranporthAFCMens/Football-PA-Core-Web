import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, OPTIONS"
};

function londonDate(value: string | Date){
  const d = value instanceof Date ? value : new Date(value);
  return new Intl.DateTimeFormat("en-CA",{timeZone:"Europe/London",year:"numeric",month:"2-digit",day:"2-digit"}).format(d);
}

const formations11={
'4-2-3-1':[{k:'gk',x:50,y:91},{k:'lb',x:16,y:73},{k:'lcb',x:38,y:77},{k:'rcb',x:62,y:77},{k:'rb',x:84,y:73},{k:'lcm',x:36,y:56},{k:'rcm',x:64,y:56},{k:'lw',x:18,y:32},{k:'am',x:50,y:33},{k:'rw',x:82,y:32},{k:'st',x:50,y:14}],
'4-3-3':[{k:'gk',x:50,y:91},{k:'lb',x:16,y:73},{k:'lcb',x:38,y:77},{k:'rcb',x:62,y:77},{k:'rb',x:84,y:73},{k:'lcm',x:28,y:43},{k:'cm',x:50,y:51},{k:'rcm',x:72,y:43},{k:'lw',x:20,y:27},{k:'st',x:50,y:14},{k:'rw',x:80,y:27}],
'4-4-2':[{k:'gk',x:50,y:91},{k:'lb',x:16,y:73},{k:'lcb',x:38,y:77},{k:'rcb',x:62,y:77},{k:'rb',x:84,y:73},{k:'lm',x:16,y:35},{k:'lcm',x:39,y:38},{k:'rcm',x:61,y:38},{k:'rm',x:84,y:35},{k:'lst',x:38,y:19},{k:'rst',x:62,y:19}],
'3-5-2':[{k:'gk',x:50,y:91},{k:'lcb',x:26,y:74},{k:'cb',x:50,y:78},{k:'rcb',x:74,y:74},{k:'lwb',x:12,y:46},{k:'lcm',x:34,y:49},{k:'cm',x:50,y:40},{k:'rcm',x:66,y:49},{k:'rwb',x:88,y:46},{k:'lst',x:38,y:19},{k:'rst',x:62,y:19}]};
const formations7={
'2-3-1':[{k:'gk',x:50,y:91},{k:'lb',x:30,y:70},{k:'rb',x:70,y:70},{k:'lm',x:20,y:45},{k:'cm',x:50,y:51},{k:'rm',x:80,y:45},{k:'st',x:50,y:18}],
'3-2-1':[{k:'gk',x:50,y:91},{k:'lb',x:22,y:70},{k:'cb',x:50,y:76},{k:'rb',x:78,y:70},{k:'lcm',x:34,y:47},{k:'rcm',x:66,y:47},{k:'st',x:50,y:18}],
'2-2-2':[{k:'gk',x:50,y:91},{k:'lb',x:30,y:70},{k:'rb',x:70,y:70},{k:'lcm',x:34,y:48},{k:'rcm',x:66,y:48},{k:'lst',x:34,y:20},{k:'rst',x:66,y:20}]
};
const formations5={
'1-2-1':[{k:'gk',x:50,y:91},{k:'lm',x:28,y:56},{k:'rm',x:72,y:56},{k:'st',x:50,y:20}],
'2-1-1':[{k:'gk',x:50,y:91},{k:'lb',x:30,y:66},{k:'rb',x:70,y:66},{k:'st',x:50,y:22}],
'1-1-2':[{k:'gk',x:50,y:91},{k:'cm',x:50,y:56},{k:'lst',x:34,y:22},{k:'rst',x:66,y:22}]
};
const formations9={
'3-4-1':[{k:'gk',x:50,y:88},{k:'lcb',x:18,y:68},{k:'cb',x:50,y:68},{k:'rcb',x:82,y:68},{k:'lm',x:13,y:43},{k:'lcm',x:38,y:47},{k:'rcm',x:62,y:47},{k:'rm',x:87,y:43},{k:'st',x:50,y:16}],
'2-4-2':[{k:'gk',x:50,y:88},{k:'lb',x:30,y:68},{k:'rb',x:70,y:68},{k:'lm',x:13,y:43},{k:'lcm',x:38,y:47},{k:'rcm',x:62,y:47},{k:'rm',x:87,y:43},{k:'lst',x:32,y:16},{k:'rst',x:68,y:16}],
'4-3-1':[{k:'gk',x:50,y:88},{k:'lb',x:13,y:65},{k:'lcb',x:38,y:70},{k:'rcb',x:62,y:70},{k:'rb',x:87,y:65},{k:'lm',x:20,y:43},{k:'cm',x:50,y:43},{k:'rm',x:80,y:43},{k:'st',x:50,y:16}],
'3-3-2':[{k:'gk',x:50,y:91},{k:'lb',x:22,y:70},{k:'cb',x:50,y:75},{k:'rb',x:78,y:70},{k:'lm',x:22,y:47},{k:'cm',x:50,y:52},{k:'rm',x:78,y:47},{k:'lst',x:38,y:20},{k:'rst',x:62,y:20}],
'3-2-3':[{k:'gk',x:50,y:91},{k:'lb',x:22,y:71},{k:'cb',x:50,y:76},{k:'rb',x:78,y:71},{k:'lcm',x:36,y:51},{k:'rcm',x:64,y:51},{k:'lw',x:20,y:24},{k:'st',x:50,y:18},{k:'rw',x:80,y:24}],
'2-3-3':[{k:'gk',x:50,y:91},{k:'lb',x:32,y:72},{k:'rb',x:68,y:72},{k:'lm',x:22,y:49},{k:'cm',x:50,y:54},{k:'rm',x:78,y:49},{k:'lw',x:20,y:24},{k:'st',x:50,y:18},{k:'rw',x:80,y:24}]
};

const layouts:Record<string,{k:string,x:number,y:number}[]>={...formations11,...formations7,...formations5,...formations9};
function startingLayout(rows:any[]){const keys=rows.map(r=>String(r.position_code||'').toLowerCase()).sort().join(',');return Object.keys(layouts).find(k=>layouts[k].map(p=>p.k).sort().join(',')===keys)||''}
async function publicLineup(sb:any,fixture:any,state:any){
  const [lr,sr,rr]=await Promise.all([
    sb.from("match_lineups").select("player_id,position_code").eq("fixture_id",fixture.id).eq("starter",true),
    sb.from("match_squads").select("player_id").eq("fixture_id",fixture.id).eq("selected",true),
    sb.from("match_events").select("player_id").eq("fixture_id",fixture.id).eq("event_type","red").eq("team_side","us")
  ]);
  if(lr.error||sr.error||rr.error)return null;
  const starters=lr.data||[];
  const started=["live","completed"].includes(String(fixture.status).toLowerCase());
  const hasLiveXi=started&&state?.current_xi&&Object.values(state.current_xi).some(Boolean);
  if(!starters.length&&!hasLiveXi)return null;
  const sf=startingLayout(starters),formation=state?.formation||sf;
  const currentMap=hasLiveXi?state.current_xi:Object.fromEntries(starters.map((r:any)=>[r.position_code,r.player_id]));
  const ids=[...new Set([...starters.map((r:any)=>r.player_id),...Object.values(currentMap),...(sr.data||[]).map((r:any)=>r.player_id)].filter(x=>typeof x==="string"&&/^[0-9a-f-]{36}$/i.test(x)))];
  if(!ids.length)return null;
  const pr=await sb.from("players").select("id,display_name,shirt_number").in("id",ids);if(pr.error)return null;
  const names=new Map<string,any>((pr.data||[]).map((r:any)=>[r.id,r]));
  const player=(id:any)=>{const p=names.get(id);return p?{name:p.display_name,number:p.shirt_number}:null};
  const red=new Set((rr.data||[]).map((r:any)=>r.player_id));
  const build=(entries:any[],form:string,positions:any,excludeRed=false)=>entries.flatMap(([k,id])=>{
    if(!id||(excludeRed&&red.has(id)))return [];const p=player(id);if(!p)return [];
    const key=String(k).toLowerCase(),fallback=layouts[form]?.find(x=>x.k===key),pos=positions?.[k]||positions?.[key]||fallback;
    return [{...p,position:key.toUpperCase(),x:typeof pos?.x==="number"?pos.x:null,y:typeof pos?.y==="number"?pos.y:null}]
  }).sort((a:any,b:any)=>(b.y??0)-(a.y??0)||(a.x??0)-(b.x??0));
  const starting=build(starters.map((r:any)=>[r.position_code,r.player_id]),sf,null);
  const current=build(Object.entries(currentMap),formation,state?.lineup_positions,started);
  const squad=(sr.data||[]).map((r:any)=>r.player_id),startingIds=new Set(starters.map((r:any)=>r.player_id)),currentIds=new Set(Object.values(currentMap));
  const bench=(excluded:Set<any>)=>squad.filter((id:any)=>!excluded.has(id)&&!red.has(id)).map(player).filter(Boolean);
  return {formation,starting_formation:sf,starting,current,starting_bench:bench(startingIds),bench:bench(currentIds)};
}
Deno.serve(async (req: Request) => {
  if(req.method === "OPTIONS") return new Response("ok",{headers:cors});
  try{
    const url = new URL(req.url);
    const token = url.searchParams.get("token");
    if(!token) return new Response(JSON.stringify({error:"Missing token"}),{status:400,headers:{...cors,"Content-Type":"application/json"}});

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const sb = createClient(supabaseUrl,serviceKey,{auth:{persistSession:false}});

    const {data:settings,error:settingsError}=await sb.from("team_settings")
      .select("team_id,period_type,period_count,period_minutes,scoreboard_token")
      .eq("scoreboard_token",token).maybeSingle();
    if(settingsError) throw settingsError;
    if(!settings) return new Response(JSON.stringify({error:"Scoreboard not found"}),{status:404,headers:{...cors,"Content-Type":"application/json"}});

    const {data:team,error:teamError}=await sb.from("teams")
      .select("id,name,club_id,badge_url,season_label")
      .eq("id",settings.team_id).single();
    if(teamError) throw teamError;

    const {data:club,error:clubError}=await sb.from("clubs")
      .select("name,short_name,badge_url,primary_colour,secondary_colour")
      .eq("id",team.club_id).single();
    if(clubError) throw clubError;

    const now = new Date();
    const today = londonDate(now);
    const {data:fixtures,error:fixtureError}=await sb.from("fixtures")
      .select("id,opponent,venue,competition,kick_off,status,home_score,away_score,updated_at")
      .eq("team_id",team.id)
      .order("kick_off",{ascending:true})
      .limit(100);
    if(fixtureError) throw fixtureError;

    const list = fixtures || [];
    const todayFixtures = list.filter(f=>f.kick_off && londonDate(f.kick_off)===today);
    const live = list.filter(f=>String(f.status).toLowerCase()==="live").sort((a,b)=>new Date(b.updated_at||b.kick_off).getTime()-new Date(a.updated_at||a.kick_off).getTime())[0];
    // Retain the result through local midnight on the finish day or at least two hours after finish.
    const completedToday = list.filter(f=>{
      if(String(f.status).toLowerCase()!=="completed")return false;
      const finished=new Date(f.updated_at||f.kick_off);
      const age=now.getTime()-finished.getTime();
      return Number.isFinite(age)&&age>=0&&(londonDate(finished)===today||age<2*60*60*1000);
    }).sort((a,b)=>new Date(b.updated_at||b.kick_off).getTime()-new Date(a.updated_at||a.kick_off).getTime())[0];
    const scheduledToday = todayFixtures.filter(f=>String(f.status).toLowerCase()==="scheduled").sort((a,b)=>Math.abs(new Date(a.kick_off).getTime()-now.getTime())-Math.abs(new Date(b.kick_off).getTime()-now.getTime()))[0];
    const next = list.filter(f=>f.kick_off && new Date(f.kick_off).getTime()>=now.getTime() && String(f.status).toLowerCase()==="scheduled").sort((a,b)=>new Date(a.kick_off).getTime()-new Date(b.kick_off).getTime())[0];
    const fixture = live || completedToday || scheduledToday || next || null;

    if(!fixture){
      return new Response(JSON.stringify({
        team:{id:team.id,name:team.name,badge_url:team.badge_url||club.badge_url||null},
        club,
        settings:{period_type:settings.period_type,period_count:settings.period_count,period_minutes:settings.period_minutes},
        fixture:null,
        state:null,
        scorers:[]
      }),{headers:{...cors,"Content-Type":"application/json","Cache-Control":"no-store"}});
    }

    const [{data:state},{data:events}] = await Promise.all([
      sb.from("match_states").select("phase,elapsed_seconds,running,home_score,away_score,updated_at,match_started_at,running_started_at,formation,current_xi,lineup_positions").eq("fixture_id",fixture.id).maybeSingle(),
      sb.from("match_events").select("event_type,player_id,related_player_id,minute,team_side,created_at,details").eq("fixture_id",fixture.id).eq("event_type","goal").order("created_at")
    ]);

    const ids=[...new Set((events||[]).flatMap(e=>[e.player_id,e.related_player_id]).filter(Boolean))];
    let names=new Map<string,string>();
    if(ids.length){
      const {data:ps}=await sb.from("players").select("id,display_name").in("id",ids);
      names=new Map((ps||[]).map(p=>[p.id,p.display_name]));
    }

    const venue=String(fixture.venue||"home").toLowerCase();
    const ourHome=venue==="home" || venue==="h" || venue==="neutral";
    const scorers=(events||[]).map(e=>({
      side:e.team_side==="us"?(ourHome?"home":"away"):(ourHome?"away":"home"),
      name:e.player_id?names.get(e.player_id)||null:null,
      assister:e.team_side==="us"&&!e.details?.own_goal&&e.related_player_id?names.get(e.related_player_id)||null:null,
      minute:e.minute
    }));

    const homeName=ourHome?(club.short_name||team.name):fixture.opponent;
    const awayName=ourHome?fixture.opponent:(club.short_name||team.name);
    const currentHome=state?.home_score ?? fixture.home_score ?? 0;
    const currentAway=state?.away_score ?? fixture.away_score ?? 0;
    const lineup=await publicLineup(sb,fixture,state).catch(()=>null);
    const liveState=state?{phase:state.phase,elapsed_seconds:state.elapsed_seconds,running:state.running,home_score:state.home_score,away_score:state.away_score,updated_at:state.updated_at,match_started_at:state.match_started_at,running_started_at:state.running_started_at}:null;
    if(liveState?.running&&liveState?.running_started_at){
      const delta=Math.max(0,Math.floor((now.getTime()-new Date(liveState.running_started_at).getTime())/1000));
      liveState.elapsed_seconds=Math.max(0,Number(liveState.elapsed_seconds||0))+delta;
    }

    return new Response(JSON.stringify({
      team:{id:team.id,name:team.name,badge_url:team.badge_url||club.badge_url||null},
      club,
      settings:{period_type:settings.period_type,period_count:settings.period_count,period_minutes:settings.period_minutes},
      fixture:{
        id:fixture.id,opponent:fixture.opponent,venue:fixture.venue,competition:fixture.competition,
        kick_off:fixture.kick_off,status:fixture.status,home_name:homeName,away_name:awayName,
        home_score:currentHome,away_score:currentAway
      },
      state:liveState,
      scorers,lineup
    }),{headers:{...cors,"Content-Type":"application/json","Cache-Control":"no-store"}});
  }catch(e){
    return new Response(JSON.stringify({error:e?.message||"Unable to load live score"}),{status:500,headers:{...cors,"Content-Type":"application/json"}});
  }
});