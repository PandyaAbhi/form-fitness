import {trainingRules} from '../local-model.mjs';
// Synthetic fixtures only: no personal health data is sent by this check.
import {writeFile} from 'node:fs/promises';
const started=Date.now();
const response=await fetch('http://127.0.0.1:11434/api/chat',{method:'POST',headers:{'Content-Type':'application/json'},signal:AbortSignal.timeout(180000),body:JSON.stringify({model:'qwen2.5:3b',think:false,stream:false,options:{num_ctx:2048,num_predict:240,temperature:0.2},messages:[{role:'system',content:'You are a concise fitness planning assistant. Never invent user records. Do not diagnose injuries. '+trainingRules},{role:'user',content:'Synthetic test: I missed Tuesday easy run. Can I double up Wednesday intervals and the missed run? Suggest a short conservative plan in three sentences. /no_think'}]})});
const data=await response.json();
if(!response.ok||data.done_reason==='length'||!data.message?.content?.trim())throw Error(data.error||'Empty response');
const qualityPassed=/no|not|avoid|don.t|skip/i.test(data.message.content)&&!/yes, you can double/i.test(data.message.content);
const report={qualityPassed,model:data.model,elapsedSeconds:(Date.now()-started)/1000,tokens:data.eval_count,tokensPerSecond:data.eval_count/(data.eval_duration/1e9),answer:data.message.content,synthetic:true};
await writeFile(new URL('../../../outputs/local-model-smoke.json',import.meta.url),JSON.stringify(report,null,2));
console.log(JSON.stringify(report,null,2));
if(!qualityPassed)process.exitCode=1;
