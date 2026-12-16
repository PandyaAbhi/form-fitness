import {mkdir} from 'node:fs/promises';import {spawnSync} from 'node:child_process';
await mkdir('work/form-local/data/unified',{recursive:true,mode:0o700});
if(process.platform==='darwin'){await mkdir('work/form-local/bin',{recursive:true});const result=spawnSync('xcrun',['swiftc','-O','work/form-local/native/workout-text.swift','-o','work/form-local/bin/workout-text'],{stdio:'inherit'});if(result.status!==0)process.exit(result.status||1);console.log('Built Mac screenshot text reader.')}else console.log('Screenshot text recognition requires macOS. Other features can be developed without it.');
console.log('Ready. Run npm start for local development. Configure Ollama and wearable integrations using docs/SETUP.md.');
