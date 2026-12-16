import { env } from 'cloudflare:workers';
import { getChatGPTUser } from '../../chatgpt-auth';
import { handleAPI } from '../../../lib/api.mjs';
export const dynamic='force-dynamic';
async function handle(request:Request){return handleAPI(request,env,await getChatGPTUser())}
export const GET=handle,POST=handle,PUT=handle,DELETE=handle;
