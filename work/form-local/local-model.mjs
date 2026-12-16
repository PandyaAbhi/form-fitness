export const trainingRules='Follow Form training rules: Never compensate for missed sessions by doubling workouts or adding extra intensity. Resume the scheduled plan or reschedule without stacking sessions. CrossFit replaces running intervals; do not add both. Reduce running if shin pain occurs; do not diagnose. Illness recovery means gradual return and delayed hard intervals. Never infer fatigue or injury from a missed session alone.';
export function localMessages(messages){
 return messages.map(m=>{
  if(typeof m.content==='string')return {...m};
  const images=[],texts=[];
  for(const part of m.content){
   if(part.type==='text')texts.push(part.text);
   else if(part.type==='image_url'){
    const match=part.image_url?.url?.match(/^data:image\/(?:jpeg|png|webp);base64,([A-Za-z0-9+/=]+)$/);
    if(!match)throw Error('Only local image uploads are supported.');
    images.push(match[1]);
   }else throw Error('Unsupported message content.');
  }
  return {role:m.role,content:texts.join('\n'),...(images.length?{images}:{})};
 });
}
export function localAnswer(data){
 if(data.error)throw Error(String(data.error));
 if(data.done_reason==='length')throw Error('The local model hit its response limit. Try a shorter question.');
 let answer=data.message?.content;
 if(typeof answer!=='string')throw Error('Local model returned no usable answer.');
 answer=answer.replace(/<think>[\s\S]*?<\/think>/g,'').trim();
 if(!answer||answer.includes('<think>'))throw Error('The local model did not finish its answer. Try again.');
 return answer;
}
export async function askLocal(messages,env=process.env){
 const converted=localMessages(messages.map(m=>m.role==='system'?{...m,content:m.content+' '+trainingRules}:m)),image=converted.some(m=>m.images?.length);
 if(image&&!env.FORM_OLLAMA_VISION_MODEL)throw Error('Food photos need a vision model. This local test currently supports text coaching only.');
 const r=await fetch('http://127.0.0.1:11434/api/chat',{method:'POST',signal:AbortSignal.timeout(120000),headers:{'Content-Type':'application/json'},body:JSON.stringify({model:image?env.FORM_OLLAMA_VISION_MODEL:(env.FORM_OLLAMA_MODEL||'qwen2.5:3b'),messages:converted,think:false,stream:false,options:{num_ctx:4096,num_predict:image?1800:600,temperature:0.2},keep_alive:'2m'})});
 const data=await r.json();if(!r.ok)throw Error(data.error||'Local model request failed.');return localAnswer(data);
}
