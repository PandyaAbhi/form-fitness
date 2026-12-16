"""Install the Mac runtime outside Documents; preserve installed live data on updates."""
from pathlib import Path
import shutil,plistlib,os
project=Path(__file__).resolve().parents[3]
base=Path.home()/'Library/Application Support/Form'
runtime=base/'runtime';runtime.mkdir(parents=True,exist_ok=True);base.chmod(0o700)
source=project/'work'
ignore=shutil.ignore_patterns('.git','node_modules','__pycache__','.pytest_cache','dist','.wrangler','.sites-runtime')
# App source updates do not replace its installed database, secrets, photos or TLS keys.
for name in ['form-local','form-server']:
 target=runtime/name;target.mkdir(exist_ok=True)
 if name=='form-local':
  for item in (source/name).iterdir():
   if item.name in ['data','service-plists','work']:continue
   dest=target/item.name
   if item.is_dir():shutil.copytree(item,dest,dirs_exist_ok=True,ignore=ignore)
   else:shutil.copy2(item,dest)
  if not (target/'data/unified/form-unified.sqlite').exists() and (source/name/'data/unified').exists():shutil.copytree(source/name/'data/unified',target/'data/unified',dirs_exist_ok=True)
 else:
  for folder in ['lib','drizzle','public/form']:
   shutil.copytree(source/name/folder,target/folder,dirs_exist_ok=True,ignore=ignore)
  
  if (source/name/'.env.oura.local').exists():
   shutil.copy2(source/name/'.env.oura.local',target/'.env.oura.local');(target/'.env.oura.local').chmod(0o600)
for name in ['form-model-runtime','form-hermes-api-env','form-hermes-home','hermes-agent']:
 target=runtime/name
 if not target.exists() and (source/name).exists():shutil.copytree(source/name,target,symlinks=True,ignore=ignore)
old=str(source);new=str(runtime)
venv=runtime/'form-hermes-api-env'
for p in venv.rglob('*'):
 if p.is_symlink():
  target=os.readlink(p)
  if target.startswith(old):p.unlink();p.symlink_to(target.replace(old,new,1))
 elif p.is_file() and (p.suffix in ['.pth','.cfg'] or p.name.startswith('__editable') or p.parent==venv/'bin'):
  try:
   data=p.read_bytes()
   if old.encode() in data:p.write_bytes(data.replace(old.encode(),new.encode()))
  except OSError:pass
for name in ['config.yaml','.env']:
 p=runtime/'form-hermes-home'/name
 if p.exists():p.write_bytes(p.read_bytes().replace(old.encode(),new.encode()));p.chmod(0o600)
logs=base/'logs';logs.mkdir(exist_ok=True);logs.chmod(0o700)
plistdir=project/'work/form-local/service-plists'
for p in plistdir.glob('com.form.mac.*.plist'):
 if p.name=='com.form.mac.hermes.plist' and not (runtime/'form-hermes-api-env/bin/hermes').exists():continue
 d=plistlib.loads(p.read_text().replace('__FORM_CHECKOUT__',str(project)).replace('__FORM_HOME__',str(Path.home())).encode())
 d['ProgramArguments']=[v.replace(str(project/'work'),str(runtime)) for v in d['ProgramArguments']]
 d['WorkingDirectory']=str(runtime/'form-local')
 d['EnvironmentVariables']={k:v.replace(str(project/'work'),str(runtime)) for k,v in d['EnvironmentVariables'].items()}
 for key in ['StandardOutPath','StandardErrorPath']:d[key]=str(logs/Path(d[key]).name)
 target=(Path.home()/'Library/LaunchAgents')/p.name
 target.write_bytes(plistlib.dumps(d));target.chmod(0o600)
print('Installed Mac runtime and private data in Application Support. Existing installed data is preserved on future updates.')
