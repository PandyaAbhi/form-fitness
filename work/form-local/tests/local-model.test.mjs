import {test} from 'node:test';
import assert from 'node:assert/strict';
import {localMessages,localAnswer} from '../local-model.mjs';
test('uploads preserve image bytes and text without fetching external URLs',()=>{
 assert.deepEqual(localMessages([{role:'user',content:[{type:'text',text:'portion unknown'},{type:'image_url',image_url:{url:'data:image/png;base64,YWJj'}}]}]),[{role:'user',content:'portion unknown',images:['YWJj']}]);
 assert.throws(()=>localMessages([{role:'user',content:[{type:'image_url',image_url:{url:'https://example.org/image.png'}}]}]));
});
test('only finished visible answers are returned',()=>{
 assert.equal(localAnswer({message:{content:'<think>internal</think>Walk gently.',thinking:'hidden'}}),'Walk gently.');
 for(const x of [{message:{content:'partial'},done_reason:'length'},{message:{content:'<think>unfinished'}},{message:{content:'',thinking:'only reasoning'}},{error:'unavailable'}])assert.throws(()=>localAnswer(x));
});
